; Formal verification of Bastet_ArrayF.Eq and Bastet_ArrayF.Ord
; (src/Bastet_ArrayF.res -> src/Bastet_ArrayF.res.mjs)
; over arbitrary (unbounded) non-negative array lengths using Z3 AUFLIA.
;
; Sync commit: 93e5600
; Covered functions in src/Bastet_ArrayF.res.mjs:
;   - Eq(E).eq(xs, ys): length(xs) === length(ys) && loop i = 0.0 .. length checking E.eq(xs[i], ys[i])
;   - Ord(O).compare(xs, ys): length(xs) < length(ys) => "less_than",
;                             length(xs) > length(ys) => "greater_than",
;                             else loop i = 0.0 .. length returning first non-"equal_to" O.compare(xs[i], ys[i])

(set-logic AUFLIA)
(set-option :produce-models true)

(declare-sort Elem 0)
(declare-fun el_cmp (Elem Elem) Int)

; Element total-order axioms for any lawful O: ORD (-1 = less_than, 0 = equal_to, 1 = greater_than)
(assert (forall ((x Elem) (y Elem))
  (or (= (el_cmp x y) (- 1)) (= (el_cmp x y) 0) (= (el_cmp x y) 1))))
(assert (forall ((x Elem))
  (= (el_cmp x x) 0)))
(assert (forall ((x Elem) (y Elem))
  (= (el_cmp x y) (- (el_cmp y x)))))
(assert (forall ((x Elem) (y Elem) (z Elem))
  (=> (and (<= (el_cmp x y) 0) (<= (el_cmp y z) 0))
      (<= (el_cmp x z) 0))))
(assert (forall ((x Elem) (y Elem) (z Elem))
  (=> (= (el_cmp x y) 0)
      (= (el_cmp x z) (el_cmp y z)))))

; Arbitrary arrays (length >= 0, element mapping Int -> Elem)
(declare-const lx Int) (declare-const xs (Array Int Elem))
(declare-const ly Int) (declare-const ys (Array Int Elem))
(declare-const lz Int) (declare-const zs (Array Int Elem))
(assert (and (>= lx 0) (>= ly 0) (>= lz 0)))

; Exact specification of Bastet_ArrayF.Ord.compare(a, la, b, lb) == r
(define-fun is_arr_cmp ((a (Array Int Elem)) (la Int) (b (Array Int Elem)) (lb Int) (r Int)) Bool
  (ite (< la lb) (= r (- 1))
  (ite (> la lb) (= r 1)
    (or
      (and (= r 0)
           (forall ((i Int)) (=> (and (<= 0 i) (< i la)) (= (el_cmp (select a i) (select b i)) 0))))
      (exists ((k Int))
        (and (<= 0 k) (< k la)
             (forall ((i Int)) (=> (and (<= 0 i) (< i k)) (= (el_cmp (select a i) (select b i)) 0)))
             (distinct (el_cmp (select a k) (select b k)) 0)
             (= r (el_cmp (select a k) (select b k)))))))))

; Exact specification of Bastet_ArrayF.Eq.eq(a, la, b, lb)
(define-fun arr_eq ((a (Array Int Elem)) (la Int) (b (Array Int Elem)) (lb Int)) Bool
  (and (= la lb)
       (forall ((i Int)) (=> (and (<= 0 i) (< i la)) (= (el_cmp (select a i) (select b i)) 0)))))

; ---------------------------------------------------------------------------
; Check 1: Ord.compare reflexivity for all arrays of arbitrary length >= 0
; ---------------------------------------------------------------------------
(echo "CHECK_1_ORD_REFLEXIVITY")
(push)
(declare-const r Int)
(assert (is_arr_cmp xs lx xs lx r))
(assert (distinct r 0))
(check-sat)
(pop)

; ---------------------------------------------------------------------------
; Check 2: Ord.compare antisymmetry for all arrays of arbitrary length >= 0
; ---------------------------------------------------------------------------
(echo "CHECK_2_ORD_ANTISYMMETRY")
(push)
(declare-const rxy Int)
(declare-const ryx Int)
(assert (is_arr_cmp xs lx ys ly rxy))
(assert (is_arr_cmp ys ly xs lx ryx))
(assert (distinct rxy (- ryx)))
(check-sat)
(pop)

; ---------------------------------------------------------------------------
; Check 3: Ord.compare transitivity for all arrays of arbitrary length >= 0
; ---------------------------------------------------------------------------
(echo "CHECK_3_ORD_TRANSITIVITY")
(push)
(declare-const rxy Int)
(declare-const ryz Int)
(declare-const rxz Int)
(assert (is_arr_cmp xs lx ys ly rxy))
(assert (is_arr_cmp ys ly zs lz ryz))
(assert (is_arr_cmp xs lx zs lz rxz))
(assert (<= rxy 0))
(assert (<= ryz 0))
(assert (> rxz 0))
(check-sat)
(pop)

; ---------------------------------------------------------------------------
; Check 4: Eq.eq <-> Ord.compare == #equal_to consistency for arbitrary length >= 0
; ---------------------------------------------------------------------------
(echo "CHECK_4_EQ_ORD_CONSISTENCY")
(push)
(declare-const rxy Int)
(assert (is_arr_cmp xs lx ys ly rxy))
(assert (distinct (arr_eq xs lx ys ly) (= rxy 0)))
(check-sat)
(pop)

; ---------------------------------------------------------------------------
; Check 5: Float64 loop termination guard for valid JS array lengths [0, 2^32 - 1]
; In Eq.eq and Ord.compare, _i starts at 0.0 and steps by +1.0 until i === length.
; Since IEEE-754 Float64 represents every integer in [0, 2^53] exactly and
; 2^32 - 1 < 2^53, check that every valid JS length is strictly below 2^53
; and non-negative.
; ---------------------------------------------------------------------------
(echo "CHECK_5_JS_LENGTH_EXACT_FLOAT64")
(push)
(declare-const len Int)
(assert (and (<= 0 len) (<= len 4294967295)))
(assert (not (and (<= 0 len) (< len 9007199254740992))))
(check-sat)
(pop)

; ---------------------------------------------------------------------------
; Check 6: Loop termination for arbitrary custom IMPL returning signed 32-bit int
; Eq.eq and Ord.compare stop only on `i === length` (equality, not `i >= length`).
; A custom IMPL returning length < 0 makes `i = 0.0, 1.0, 2.0, ...` never hit length.
; Expected on commit 93e5600: SAT (FINDING for negative custom IMPL length)
; ---------------------------------------------------------------------------
(echo "CHECK_6_CUSTOM_IMPL_NEGATIVE_LENGTH")
(push)
(declare-const len Int)
(assert (and (<= (- 2147483648) len) (<= len 2147483647)))
(assert (forall ((step Int)) (=> (>= step 0) (distinct step len))))
(check-sat)
(get-value (len))
(pop)
