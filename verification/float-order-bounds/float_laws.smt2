; Formal verification of Bastet_Float (src/Bastet_Float.res -> src/Bastet_Float.res.mjs)
; over all 2^64 IEEE-754 Float64 bit patterns using Z3 QF_FP.
;
; Sync commit: 93e5600
; Covered functions in src/Bastet_Float.res.mjs:
;   - approximately_equal(tolerance, a, b) = tolerance >= 0.0 && (a === b || Math.abs(a - b) <= tolerance)
;   - Eq.eq(a, b) = a === b || (Number.isNaN(a) && Number.isNaN(b))
;   - Ord.compare(a, b) = total order with -0.0 == +0.0 and NaN ordered greatest (equal to itself)
;   - Bounded.top = Number.MAX_VALUE (+1.7976931348623157e+308)
;   - Bounded.bottom = -Number.MAX_VALUE (-1.7976931348623157e+308)

(set-logic QF_FP)
(set-option :produce-models true)

; Exact IEEE-754 Float64 semantics of Bastet_Float.Eq.eq(a, b)
(define-fun float_eq ((a Float64) (b Float64)) Bool
  (or (fp.eq a b) (and (fp.isNaN a) (fp.isNaN b))))

; Exact IEEE-754 Float64 semantics of Bastet_Float.Ord.compare(a, b)
;   if (a < b) return "less_than";
;   else if (a > b) return "greater_than";
;   else if (a === b) return "equal_to";
;   else if (Number.isNaN(a)) return Number.isNaN(b) ? "equal_to" : "greater_than";
;   else return "less_than";
(define-fun cmp_lt ((a Float64) (b Float64)) Bool
  (or (fp.lt a b)
      (and (not (fp.lt a b)) (not (fp.gt a b)) (not (fp.eq a b))
           (not (fp.isNaN a)))))

(define-fun cmp_gt ((a Float64) (b Float64)) Bool
  (or (and (not (fp.lt a b)) (fp.gt a b))
      (and (not (fp.lt a b)) (not (fp.gt a b)) (not (fp.eq a b))
           (fp.isNaN a) (not (fp.isNaN b)))))

(define-fun cmp_eq ((a Float64) (b Float64)) Bool
  (or (and (not (fp.lt a b)) (not (fp.gt a b)) (fp.eq a b))
      (and (not (fp.lt a b)) (not (fp.gt a b)) (not (fp.eq a b))
           (fp.isNaN a) (fp.isNaN b))))

(define-fun cmp_le ((a Float64) (b Float64)) Bool (not (cmp_gt a b)))

(define-const FP_MAX_VALUE     Float64 (fp #b0 #b11111111110 #xfffffffffffff)) ; +1.7976931348623157e+308 (Number.MAX_VALUE)
(define-const FP_NEG_MAX_VALUE Float64 (fp.neg FP_MAX_VALUE))                 ; -1.7976931348623157e+308 (-Number.MAX_VALUE)
(define-const FP_ZERO          Float64 (_ +zero 11 53))

; Exact IEEE-754 Float64 semantics of Bastet_Float.approximately_equal(tol, a, b)
(define-fun approx_eq ((tol Float64) (a Float64) (b Float64)) Bool
  (and (fp.geq tol FP_ZERO)
       (or (fp.eq a b)
           (fp.leq (fp.abs (fp.sub RNE a b)) tol))))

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
  (= (float_eq a b) (cmp_eq a b))
  (= (fp.eq a b) (float_eq a b))
)))
(check-sat)
(pop)

; ---------------------------------------------------------------------------
; Check 2: Ord + Eq total-order, trichotomy, NaN-greatest, and consistency
; over ALL 2^64 Float64 bit patterns (including all NaN payloads)
; ---------------------------------------------------------------------------
(echo "CHECK_2_ORD_ALL_FLOATS")
(push)
(declare-const a Float64)
(declare-const b Float64)
(declare-const c Float64)
(assert (not (and
  ; Trichotomy (exactly one of lt, eq, gt holds)
  (or (cmp_lt a b) (cmp_eq a b) (cmp_gt a b))
  (not (and (cmp_lt a b) (cmp_eq a b)))
  (not (and (cmp_lt a b) (cmp_gt a b)))
  (not (and (cmp_eq a b) (cmp_gt a b)))
  ; Ord laws: reflexivity, antisymmetry, transitivity
  (cmp_eq a a)
  (= (cmp_lt a b) (cmp_gt b a))
  (= (cmp_eq a b) (cmp_eq b a))
  (=> (and (cmp_le a b) (cmp_le b a)) (float_eq a b))
  (=> (and (cmp_le a b) (cmp_le b c)) (cmp_le a c))
  ; Eq equivalence laws & Eq-Ord consistency
  (float_eq a a)
  (= (float_eq a b) (float_eq b a))
  (=> (and (float_eq a b) (float_eq b c)) (float_eq a c))
  (= (float_eq a b) (cmp_eq a b))
  ; NaN ordered strictly after every non-NaN float
  (=> (and (not (fp.isNaN a)) (fp.isNaN b)) (cmp_lt a b))
)))
(check-sat)
(pop)

; ---------------------------------------------------------------------------
; Check 3: Bounded.bottom <= a <= Bounded.top over ALL finite Float64 values
; ---------------------------------------------------------------------------
(echo "CHECK_3_BOUNDED_FINITE_ALL")
(push)
(declare-const a Float64)
(assert (and (not (fp.isNaN a)) (not (fp.isInfinite a))))
(assert (not (and (cmp_le FP_NEG_MAX_VALUE a) (cmp_le a FP_MAX_VALUE))))
(check-sat)
(pop)

; ---------------------------------------------------------------------------
; Check 4: Bounded.bottom <= a <= Bounded.top over all strictly positive finite Float64
; ---------------------------------------------------------------------------
(echo "CHECK_4_BOUNDED_FINITE_POS")
(push)
(declare-const a Float64)
(assert (and (not (fp.isNaN a)) (not (fp.isInfinite a)) (fp.gt a FP_ZERO)))
(assert (not (and (cmp_le FP_NEG_MAX_VALUE a) (cmp_le a FP_MAX_VALUE))))
(check-sat)
(pop)

; ---------------------------------------------------------------------------
; Check 5: approximately_equal(~tolerance, a, a) for all finite a and tolerance >= 0
; ---------------------------------------------------------------------------
(echo "CHECK_5_APPROX_EQ_REFL_FINITE")
(push)
(declare-const a Float64)
(declare-const tol Float64)
(assert (and (not (fp.isNaN a)) (not (fp.isInfinite a)) (fp.geq tol FP_ZERO)))
(assert (not (approx_eq tol a a)))
(check-sat)
(pop)

; ---------------------------------------------------------------------------
; Check 6: approximately_equal(~tolerance, a, a) for all non-NaN a (incl. +/-Infinity)
; ---------------------------------------------------------------------------
(echo "CHECK_6_APPROX_EQ_REFL_NON_NAN")
(push)
(declare-const a Float64)
(declare-const tol Float64)
(assert (and (not (fp.isNaN a)) (fp.geq tol FP_ZERO)))
(assert (not (approx_eq tol a a)))
(check-sat)
(pop)

; ---------------------------------------------------------------------------
; Check 7: approximately_equal negative/NaN tolerance rejection
; and NaN operand rejection over ALL 2^64 Float64 bit patterns
; ---------------------------------------------------------------------------
(echo "CHECK_7_APPROX_EQ_GUARDS")
(push)
(declare-const a Float64)
(declare-const b Float64)
(declare-const tol Float64)
(assert (not (and
  (=> (or (fp.lt tol FP_ZERO) (fp.isNaN tol)) (not (approx_eq tol a b)))
  (=> (or (fp.isNaN a) (fp.isNaN b)) (not (approx_eq tol a b)))
)))
(check-sat)
(pop)
