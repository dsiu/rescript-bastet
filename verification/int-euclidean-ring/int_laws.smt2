; Formal verification of Bastet_Int (src/Bastet_Int.res -> src/Bastet_Int.res.mjs)
; over all 2^32 signed 32-bit integers using Z3 QF_NIA.
;
; Sync commit: 93e5600
; Covered functions in src/Bastet_Int.res.mjs:
;   - Additive.Group: append(a, b) = (a + b) | 0, inverse(a) = (-1 * a) | 0, empty = 0
;   - Ord / Bounded: compare = unsafe_compare, bottom = -2147483648, top = 2147483647
;   - Euclidean_Ring:
;       degree(a) = Primitive_int.min(Pervasives.abs(a), Pervasives.max_int)
;       divide(a, b) = Primitive_int.div(a, b) = (a / b) | 0  (b != 0)
;       modulo(a, b) = Primitive_int.mod_(a, b) = a % b       (b != 0)

(set-logic QF_NIA)
(set-option :produce-models true)

(define-const MIN_INT Int (- 2147483648)) ; -2^31
(define-const MAX_INT Int 2147483647)     ;  2^31 - 1
(define-const TWO31   Int 2147483648)
(define-const TWO32   Int 4294967296)

(define-fun in_i32 ((x Int)) Bool
  (and (<= MIN_INT x) (<= x MAX_INT)))

(define-fun math_abs ((x Int)) Int
  (ite (>= x 0) x (- x)))

; Exact 32-bit signed wrap (x | 0) for any x in [-2^32, 2^32 - 1]
(define-fun wrap32 ((x Int)) Int
  (ite (< x MIN_INT) (+ x TWO32)
  (ite (> x MAX_INT) (- x TWO32) x)))

; Bastet_Int.Additive.Group.append(a, b) = (a + b) | 0
(define-fun add32 ((a Int) (b Int)) Int
  (wrap32 (+ a b)))

; Bastet_Int.Additive.Group.inverse(a) = (-1 * a) | 0
(define-fun inv32 ((a Int)) Int
  (wrap32 (* (- 1) a)))

; Pervasives.abs(x): if (x >= 0) return x; else return -x | 0;
(define-fun js_abs ((x Int)) Int
  (ite (>= x 0) x (wrap32 (- x))))

; Primitive_int.min(x, y): if (x < y) return x; else return y;
(define-fun js_min ((x Int) (y Int)) Int
  (ite (< x y) x y))

; Bastet_Int.Euclidean_Ring.degree(a) = Primitive_int.min(Pervasives.abs(a), Pervasives.max_int)
(define-fun degree ((a Int)) Int
  (js_min (js_abs a) MAX_INT))

; Truncated-toward-zero division relation for JS (a / b | 0, a % b):
; (q_raw, r) is uniquely determined by: a = q_raw * b + r, |r| < |b|, sign(r) = sign(a) or r = 0
(define-fun is_trunc_div ((a Int) (b Int) (q_raw Int) (r Int)) Bool
  (and
    (distinct b 0)
    (= a (+ (* q_raw b) r))
    (< (math_abs r) (math_abs b))
    (=> (>= a 0) (>= r 0))
    (=> (<= a 0) (<= r 0))))

; ---------------------------------------------------------------------------
; Check 1: Ord + Bounded laws over all 2^32 signed 32-bit ints
; (reflexivity, antisymmetry, transitivity, bottom <= a <= top)
; ---------------------------------------------------------------------------
(echo "CHECK_1_ORD_BOUNDED")
(push)
(declare-const a Int)
(declare-const b Int)
(declare-const c Int)
(assert (and (in_i32 a) (in_i32 b) (in_i32 c)))
(assert (not (and
  (<= a a)
  (=> (and (<= a b) (<= b a)) (= a b))
  (=> (and (<= a b) (<= b c)) (<= a c))
  (<= MIN_INT a)
  (<= a MAX_INT)
)))
(check-sat)
(pop)

; ---------------------------------------------------------------------------
; Check 2: Additive.Abelian_Group laws over all 2^32 signed 32-bit ints
; (associativity, commutativity, identity, inverse — including min_int)
; ---------------------------------------------------------------------------
(echo "CHECK_2_ADDITIVE_GROUP")
(push)
(declare-const a Int)
(declare-const b Int)
(declare-const c Int)
(assert (and (in_i32 a) (in_i32 b) (in_i32 c)))
(assert (not (and
  (= (add32 (add32 a b) c) (add32 a (add32 b c)))
  (= (add32 a b) (add32 b a))
  (= (add32 a 0) a)
  (= (add32 0 a) a)
  (= (add32 a (inv32 a)) 0)
  (= (add32 (inv32 a) a) 0)
)))
(check-sat)
(pop)

; ---------------------------------------------------------------------------
; Check 3: Euclidean_Ring division identity over all 2^64 pairs (a, b), b != 0
; Proves:
;   (1) |q * b| <= 2^31 (so JS Float64 q * b never loses precision before | 0)
;   (2) a == ((q * b) | 0) + r | 0
; ---------------------------------------------------------------------------
(echo "CHECK_3_DIVISION_IDENTITY")
(push)
(declare-const a Int)
(declare-const b Int)
(declare-const q_raw Int)
(declare-const r Int)
(assert (and (in_i32 a) (in_i32 b) (is_trunc_div a b q_raw r)))
(assert (let ((q (wrap32 q_raw)))
  (not (and
    (<= (math_abs (* q b)) TWO31)
    (= a (add32 (wrap32 (* q b)) r))))))
(check-sat)
(pop)

; ---------------------------------------------------------------------------
; Check 4: Euclidean_Ring.non_negative_degree over ALL 2^32 ints
; Bastet_Verify.Compare.Euclidean_Ring.non_negative_degree:
;   a == 0 || degree(a) >= 0
; Expected on commit 93e5600: SAT (FINDING at a = -2147483648)
; ---------------------------------------------------------------------------
(echo "CHECK_4_NON_NEGATIVE_DEGREE_ALL")
(push)
(declare-const a Int)
(assert (and (in_i32 a) (distinct a 0)))
(assert (< (degree a) 0))
(check-sat)
(get-value (a (degree a)))
(pop)

; ---------------------------------------------------------------------------
; Check 5: Euclidean_Ring.non_negative_degree for a != min_int
; Expected: UNSAT (proven for all [-2147483647, 2147483647])
; ---------------------------------------------------------------------------
(echo "CHECK_5_NON_NEGATIVE_DEGREE_EXCL_MIN_INT")
(push)
(declare-const a Int)
(assert (and (in_i32 a) (distinct a 0) (distinct a MIN_INT)))
(assert (< (degree a) 0))
(check-sat)
(pop)

; ---------------------------------------------------------------------------
; Check 6: Euclidean_Ring.remainder degree bound over ALL 2^64 pairs, b != 0
; Bastet_Verify.Compare.Euclidean_Ring.remainder:
;   b != 0 => (r == 0 || degree(r) < degree(b))
; Expected on commit 93e5600: SAT (FINDING when b = -2147483648 and a % b != 0)
; ---------------------------------------------------------------------------
(echo "CHECK_6_REMAINDER_DEGREE_ALL")
(push)
(declare-const a Int)
(declare-const b Int)
(declare-const q_raw Int)
(declare-const r Int)
(assert (and (in_i32 a) (in_i32 b) (is_trunc_div a b q_raw r) (distinct r 0)))
(assert (not (< (degree r) (degree b))))
(check-sat)
(get-value (a b (wrap32 q_raw) r (degree r) (degree b)))
(pop)

; ---------------------------------------------------------------------------
; Check 7: Euclidean_Ring.remainder degree bound for b != 0 && b != min_int
; Expected: UNSAT (proven for all 2^64 pairs with b != 0 and b != -2147483648)
; ---------------------------------------------------------------------------
(echo "CHECK_7_REMAINDER_DEGREE_EXCL_MIN_INT")
(push)
(declare-const a Int)
(declare-const b Int)
(declare-const q_raw Int)
(declare-const r Int)
(assert (and (in_i32 a) (in_i32 b) (distinct b MIN_INT) (is_trunc_div a b q_raw r) (distinct r 0)))
(assert (not (< (degree r) (degree b))))
(check-sat)
(pop)
