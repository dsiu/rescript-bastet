; Formal verification of Bastet_Float (src/Bastet_Float.res -> src/Bastet_Float.res.mjs)
; over all 2^64 IEEE-754 Float64 bit patterns using Z3 QF_FP.
;
; Sync commit: 93e5600
; Covered functions in src/Bastet_Float.res.mjs:
;   - approximately_equal(tolerance, a, b) = Math.abs(a - b) <= tolerance
;   - Eq.eq = Primitive_object.equal (JS ===, where -0.0 === +0.0 and NaN !== NaN)
;   - Ord.compare = Bastet_Interface.unsafe_compare (a < b ? "less_than" : a === b ? "equal_to" : "greater_than")
;   - Bounded.top = Number.MAX_VALUE (1.7976931348623157e+308)
;   - Bounded.bottom = Number.MIN_VALUE (5e-324)

(set-logic QF_FP)
(set-option :produce-models true)

; Exact IEEE-754 Float64 semantics of Bastet_Interface.unsafe_compare(a, b)
(define-fun cmp_lt ((a Float64) (b Float64)) Bool (fp.lt a b))
(define-fun cmp_eq ((a Float64) (b Float64)) Bool (and (not (fp.lt a b)) (fp.eq a b)))
(define-fun cmp_gt ((a Float64) (b Float64)) Bool (and (not (fp.lt a b)) (not (fp.eq a b))))
(define-fun cmp_le ((a Float64) (b Float64)) Bool (not (cmp_gt a b)))

(define-const FP_MIN_VALUE Float64 (fp #b0 #b00000000000 #x0000000000001)) ; +5e-324 (Number.MIN_VALUE)
(define-const FP_MAX_VALUE Float64 (fp #b0 #b11111111110 #xfffffffffffff)) ; +1.7976931348623157e+308 (Number.MAX_VALUE)
(define-const FP_ZERO      Float64 (_ +zero 11 53))

; ---------------------------------------------------------------------------
; Check 1: Ord + Eq total-order and consistency over all non-NaN Float64 values
; (including -0.0, +0.0, subnormals, -Infinity, +Infinity)
; ---------------------------------------------------------------------------
(echo "CHECK_1_ORD_NON_NAN")
(push)
(declare-const a Float64)
(declare-const b Float64)
(declare-const c Float64)
(assert (and (not (fp.isNaN a)) (not (fp.isNaN b)) (not (fp.isNaN c))))
(assert (not (and
  (cmp_eq a a)
  (= (cmp_lt a b) (cmp_gt b a))
  (= (cmp_eq a b) (cmp_eq b a))
  (=> (and (cmp_le a b) (cmp_le b c)) (cmp_le a c))
  (= (fp.eq a b) (cmp_eq a b))
)))
(check-sat)
(pop)

; ---------------------------------------------------------------------------
; Check 2: Ord reflexivity & antisymmetry over ALL Float64 values (incl. NaN)
; Expected on commit 93e5600: SAT (FINDING at NaN)
; ---------------------------------------------------------------------------
(echo "CHECK_2_ORD_ALL_FLOATS")
(push)
(declare-const a Float64)
(declare-const b Float64)
(assert (not (and
  (cmp_eq a a)
  (= (cmp_lt a b) (cmp_gt b a))
)))
(check-sat)
(get-value (a b))
(pop)

; ---------------------------------------------------------------------------
; Check 3: Bounded.bottom <= a <= Bounded.top over ALL finite Float64 values
; Expected on commit 93e5600: SAT (FINDING: bottom = 5e-324 > 0.0 and > all negatives)
; ---------------------------------------------------------------------------
(echo "CHECK_3_BOUNDED_FINITE_ALL")
(push)
(declare-const a Float64)
(assert (and (not (fp.isNaN a)) (not (fp.isInfinite a))))
(assert (not (and (cmp_le FP_MIN_VALUE a) (cmp_le a FP_MAX_VALUE))))
(check-sat)
(get-value (a))
(pop)

; ---------------------------------------------------------------------------
; Check 4: Bounded.bottom <= a <= Bounded.top over all strictly positive finite Float64
; Expected: UNSAT (proven for all finite a > 0.0)
; ---------------------------------------------------------------------------
(echo "CHECK_4_BOUNDED_FINITE_POS")
(push)
(declare-const a Float64)
(assert (and (not (fp.isNaN a)) (not (fp.isInfinite a)) (fp.gt a FP_ZERO)))
(assert (not (and (cmp_le FP_MIN_VALUE a) (cmp_le a FP_MAX_VALUE))))
(check-sat)
(pop)

; ---------------------------------------------------------------------------
; Check 5: approximately_equal(~tolerance, a, a) for all finite a and tolerance >= 0
; Expected: UNSAT (proven for all finite a and tolerance >= 0.0)
; ---------------------------------------------------------------------------
(echo "CHECK_5_APPROX_EQ_REFL_FINITE")
(push)
(declare-const a Float64)
(declare-const tol Float64)
(assert (and (not (fp.isNaN a)) (not (fp.isInfinite a)) (fp.geq tol FP_ZERO)))
(assert (not (fp.leq (fp.abs (fp.sub RNE a a)) tol)))
(check-sat)
(pop)

; ---------------------------------------------------------------------------
; Check 6: approximately_equal(~tolerance, a, a) for all non-NaN a (incl. +/-Infinity)
; Expected on commit 93e5600: SAT (FINDING at +/-Infinity because Inf - Inf = NaN)
; ---------------------------------------------------------------------------
(echo "CHECK_6_APPROX_EQ_REFL_NON_NAN")
(push)
(declare-const a Float64)
(declare-const tol Float64)
(assert (and (not (fp.isNaN a)) (fp.geq tol FP_ZERO)))
(assert (not (fp.leq (fp.abs (fp.sub RNE a a)) tol)))
(check-sat)
(get-value (a tol))
(pop)
