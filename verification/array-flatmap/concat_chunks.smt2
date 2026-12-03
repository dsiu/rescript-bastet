; Formal bit-vector model of Bastet_Array.concat_chunks (src/Bastet_Array.res:15-35)
; and its compiled JavaScript (src/Bastet_Array.res.mjs:28-43).
;
; Compiled JS under verification:
;   let count = chunks.length;                              // uint32 in [0, 2^32 - 1]
;   if (count <= 1024) { return [].concat(...chunks); }
;   let batch_count = Math.ceil(count / 1024) | 0;          // int32
;   _chunks = Stdlib_Array.fromInitializer(batch_count, i => {
;     let start = i * 1024;                                 // float64
;     let end = Math.min(count, start + 1024);              // float64
;     return [].concat(...chunks.slice(start, end));
;   });
;
; Bit-vector conventions:
;   - 64-bit bit-vectors represent exact mathematical / Float64 integer values
;     (all integers in [-2^53, 2^53] are exact in IEEE-754 Float64, and division
;     by 1024 = 2^10 is exact for all uint32 values).
;   - 32-bit signed bit-vectors represent JS ToInt32 (`| 0`) values.

(set-logic QF_BV)
(set-option :produce-models true)

(define-fun U32_MAX () (_ BitVec 64) #x00000000ffffffff) ; 4294967295 = 2^32 - 1
(define-fun I32_MAX () (_ BitVec 64) #x000000007fffffff) ; 2147483647 = 2^31 - 1
(define-fun F64_MAX_SAFE_INT () (_ BitVec 64) #x001fffffffffffff) ; 2^53 - 1
(define-fun BATCH64 () (_ BitVec 64) #x0000000000000400) ; 1024

; Truncate a 64-bit JS integer to signed 32-bit int (`x | 0`).
(define-fun to_i32 ((x (_ BitVec 64))) (_ BitVec 32)
  ((_ extract 31 0) x))

; Sign-extend a 32-bit int back to 64-bit signed integer (its JS Number value).
(define-fun i32_to_s64 ((x (_ BitVec 32))) (_ BitVec 64)
  ((_ sign_extend 32) x))

; Signed 64-bit min (exact model of Math.min on integers in [-2^53, 2^53]).
(define-fun min_s64 ((a (_ BitVec 64)) (b (_ BitVec 64))) (_ BitVec 64)
  (ite (bvsle a b) a b))

; Exact mathematical ceil(count / 1024) for count > 0.
(define-fun math_batch_count ((count (_ BitVec 64))) (_ BitVec 64)
  (bvadd (bvudiv (bvsub count #x0000000000000001) BATCH64) #x0000000000000001))

; Exact compiled batch_count = Math.ceil(count / 1024) | 0.
; Since 1024 = 2^10 and count <= 2^32 - 1 < 2^53, count / 1024 is exact in IEEE-754 Float64.
(define-fun js_batch_count ((count (_ BitVec 64))) (_ BitVec 32)
  (to_i32 (math_batch_count count)))

; Exact compiled start = i * 1024 (Float64) for 32-bit signed i.
(define-fun js_start ((i (_ BitVec 32))) (_ BitVec 64)
  (bvmul (i32_to_s64 i) BATCH64))

; Exact compiled end = Math.min(count, start + 1024) (Float64).
(define-fun js_end ((count (_ BitVec 64)) (i (_ BitVec 32))) (_ BitVec 64)
  (let ((s (js_start i)))
    (min_s64 count (bvadd s BATCH64))))

; Exact mathematical end = min(count, (i + 1) * 1024).
(define-fun math_end ((count (_ BitVec 64)) (i64 (_ BitVec 64))) (_ BitVec 64)
  (let ((next_start (bvmul (bvadd i64 #x0000000000000001) BATCH64)))
    (ite (bvule count next_start) count next_start)))

; ============================================================================
; CHECK 1: Full uint32 domain — batch_count must equal ceil(count / 1024)
;          and satisfy 1 <= batch_count < count for all 1024 < count <= 2^32-1.
; ============================================================================
(push)
(declare-const count (_ BitVec 64))
(assert (bvugt count BATCH64))
(assert (bvule count U32_MAX))
(define-fun bc () (_ BitVec 64) (i32_to_s64 (js_batch_count count)))
(define-fun expected_bc () (_ BitVec 64) (math_batch_count count))
(assert (not (and
  (bvsgt bc #x0000000000000000)
  (bvslt bc count)
  (= bc expected_bc))))
(echo "CHECK_1_FULL_U32_BATCH_COUNT")
(check-sat)
(pop)

; ============================================================================
; CHECK 2: Full uint32 domain — for every count with valid batch_count,
;          every batch i in [0, batch_count) must slice the exact contiguous
;          non-negative range [i*1024, min(count, (i+1)*1024)) and stay within
;          exact Float64 integer range (<= 2^53 - 1).
; ============================================================================
(push)
(declare-const count (_ BitVec 64))
(declare-const i64 (_ BitVec 64))
(assert (bvugt count BATCH64))
(assert (bvule count U32_MAX))
(define-fun bc () (_ BitVec 64) (i32_to_s64 (js_batch_count count)))
(assert (= bc (math_batch_count count)))
(assert (bvuge i64 #x0000000000000000))
(assert (bvult i64 bc))
(define-fun i32 () (_ BitVec 32) (to_i32 i64))
(define-fun s () (_ BitVec 64) (js_start i32))
(define-fun e () (_ BitVec 64) (js_end count i32))
(define-fun expected_s () (_ BitVec 64) (bvmul i64 BATCH64))
(define-fun expected_e () (_ BitVec 64) (math_end count i64))
(assert (not (and
  (= s expected_s)
  (= e expected_e)
  (bvsge s #x0000000000000000)
  (bvslt s e)
  (bvsle e count)
  (bvule (bvsub e s) BATCH64)
  (bvule (bvadd s BATCH64) F64_MAX_SAFE_INT))))
(echo "CHECK_2_FULL_U32_SLICE_BOUNDS")
(check-sat)
(pop)

; ============================================================================
; CHECK 3: Signed 31-bit subrange (1024 < count <= 2^31 - 1) — batch_count.
; ============================================================================
(push)
(declare-const count (_ BitVec 64))
(assert (bvugt count BATCH64))
(assert (bvule count I32_MAX))
(define-fun bc () (_ BitVec 64) (i32_to_s64 (js_batch_count count)))
(define-fun expected_bc () (_ BitVec 64) (math_batch_count count))
(assert (not (and
  (bvsgt bc #x0000000000000000)
  (bvslt bc count)
  (= bc expected_bc))))
(echo "CHECK_3_I32_SUBRANGE_BATCH_COUNT")
(check-sat)
(pop)

; ============================================================================
; CHECK 4: Signed 31-bit subrange (1024 < count <= 2^31 - 1) — slice partition.
; ============================================================================
(push)
(declare-const count (_ BitVec 64))
(declare-const i64 (_ BitVec 64))
(assert (bvugt count BATCH64))
(assert (bvule count I32_MAX))
(define-fun bc () (_ BitVec 64) (i32_to_s64 (js_batch_count count)))
(assert (bvuge i64 #x0000000000000000))
(assert (bvult i64 bc))
(define-fun i32 () (_ BitVec 32) (to_i32 i64))
(define-fun s () (_ BitVec 64) (js_start i32))
(define-fun e () (_ BitVec 64) (js_end count i32))
(define-fun expected_s () (_ BitVec 64) (bvmul i64 BATCH64))
(define-fun expected_e () (_ BitVec 64) (math_end count i64))
(assert (not (and
  (= s expected_s)
  (= e expected_e)
  (bvsge s #x0000000000000000)
  (bvslt s e)
  (bvsle e count)
  (bvule (bvsub e s) BATCH64))))
(echo "CHECK_4_I32_SUBRANGE_SLICE_BOUNDS")
(check-sat)
(pop)
