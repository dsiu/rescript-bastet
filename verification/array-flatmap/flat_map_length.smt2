; Formal IEEE-754 Float64 + bit-vector model of Bastet_ArrayF.Make flat_map length
; accumulation and overflow guard (src/Bastet_ArrayF.res,
; src/Bastet_ArrayF.res.mjs).
;
; Compiled JS under verification:
;   let chunk_length = chunk.length;        // uint32 in [0, 2^32 - 1]
;   let length$1 = length + chunk_length;   // IEEE-754 Float64 addition
;   if (length$1 > 4294967295.0) {
;     return { TAG: "Native", _0: concat_chunks(chunks).concat(chunk) };
;   } else {
;     if (chunk_length !== 0) {
;       chunks.push(chunk);
;     }
;     return { TAG: "Collecting", _0: length$1 };
;   }
;
; Inductive invariant:
;   While in Collecting(length), `length` is an exact IEEE-754 Float64
;   integer in [0, 4294967295] equal to the mathematical sum of all prior
;   chunk lengths.
;
; Properties proved for ALL prev_len, chunk_len in [0, 2^32 - 1]:
;   1. Float64 addition `prev_len + chunk_len` has zero rounding error and
;      equals the exact 64-bit unsigned sum.
;   2. The branch condition `length$1 > 4294967295.0` agrees with the exact
;      mathematical inequality `prev_len + chunk_len > 4294967295`.

(set-logic QF_FPBV)
(set-option :produce-models true)

(define-fun U32_MAX () (_ BitVec 33) #b011111111111111111111111111111111) ; 4294967295
(define-fun LIMIT_FP () Float64 ((_ to_fp_unsigned 11 53) RNE U32_MAX))

(declare-const prev_len (_ BitVec 33))
(declare-const chunk_len (_ BitVec 33))

(assert (bvule prev_len U32_MAX))
(assert (bvule chunk_len U32_MAX))

(define-fun prev_fp () Float64 ((_ to_fp_unsigned 11 53) RNE prev_len))
(define-fun chunk_fp () Float64 ((_ to_fp_unsigned 11 53) RNE chunk_len))
(define-fun next_fp () Float64 (fp.add RNE prev_fp chunk_fp))

(define-fun next_exact () (_ BitVec 33) (bvadd prev_len chunk_len))
(define-fun next_exact_fp () Float64 ((_ to_fp_unsigned 11 53) RNE next_exact))

(define-fun fp_triggers_overflow () Bool (fp.gt next_fp LIMIT_FP))
(define-fun math_triggers_overflow () Bool (bvugt next_exact U32_MAX))

(assert (not (and
  (fp.eq next_fp next_exact_fp)
  (= fp_triggers_overflow math_triggers_overflow))))

(echo "CHECK_5_FLAT_MAP_FLOAT64_OVERFLOW_GUARD")
(check-sat)
