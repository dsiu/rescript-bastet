; Formal verification of Bastet_Bool, Bastet_String, and Bastet_Result core
; (src/Bastet_Bool.res, src/Bastet_String.res, src/Bastet_Result.res)
; Sync commit: 93e5600
; Logic: ALL (QF_SLIA + Bool)

(set-logic ALL)

; ---------------------------------------------------------------------------
; CHECK 1: Bastet_Bool — Conjunctive/Disjunctive Monoids & Medial_Magma,
;          Ord/Bounded, Heyting_Algebra, Involutive_Heyting_Algebra, Boolean_Algebra
; ---------------------------------------------------------------------------
(echo "CHECK_1_BOOL_ALGEBRA")
(push)
(declare-const a Bool)
(declare-const b Bool)
(declare-const c Bool)
(declare-const d Bool)
(define-fun b_le ((x Bool) (y Bool)) Bool (=> x y))
(define-fun b_imp ((x Bool) (y Bool)) Bool (or (not x) y))
(assert (or
  ; Conjunctive & Disjunctive Monoid + Medial_Magma
  (not (= (and (and a b) c) (and a (and b c))))
  (not (= (and a true) a))
  (not (= (and true a) a))
  (not (= (and (and a b) (and c d)) (and (and a c) (and b d))))
  (not (= (or (or a b) c) (or a (or b c))))
  (not (= (or a false) a))
  (not (= (or false a) a))
  (not (= (or (or a b) (or c d)) (or (or a c) (or b d))))
  ; Bounded: false <= a <= true
  (not (b_le false a))
  (not (b_le a true))
  ; Heyting pseudocomplement: not(a) == implies(a, false)
  (not (= (not a) (b_imp a false)))
  ; Heyting relative_pseudocomplement: (c && a) <= b <=> c <= implies(a, b)
  (not (= (b_le (and c a) b) (b_le c (b_imp a b))))
  ; Involutive: not(not(a)) == a
  (not (= (not (not a)) a))
  ; Boolean excluded middle: a || not(a) == true
  (not (= (or a (not a)) true))))
(check-sat)
(pop)

; ---------------------------------------------------------------------------
; CHECK 2: Bastet_String — Monoid, Semigroup, Quasigroup cancellativity, Loop (unbounded)
; ---------------------------------------------------------------------------
(echo "CHECK_2_STRING_MONOID_QUASIGROUP")
(push)
(declare-const a String)
(declare-const b String)
(declare-const c String)
(assert (or
  ; Associativity
  (not (= (str.++ (str.++ a b) c) (str.++ a (str.++ b c))))
  ; Identity
  (not (= (str.++ "" a) a))
  (not (= (str.++ a "") a))
  ; Left cancellativity
  (and (= (str.++ a b) (str.++ a c)) (not (= b c)))
  ; Right cancellativity
  (and (= (str.++ b a) (str.++ c a)) (not (= b c)))))
(check-sat)
(pop)

; ---------------------------------------------------------------------------
; CHECK 3: Bastet_Result.Ord & Bounded total order laws
;   tag = 0 (Error), tag = 1 (Ok)
;   Error(_) < Ok(_)
; ---------------------------------------------------------------------------
(echo "CHECK_3_RESULT_ORD_BOUNDED")
(push)
(declare-const ta Int) (declare-const va Int)
(declare-const tb Int) (declare-const vb Int)
(declare-const tc Int) (declare-const vc Int)
; Bounded inner values in [0, 10]
(define-fun valid_r ((t Int) (v Int)) Bool
  (and (or (= t 0) (= t 1)) (<= 0 v) (<= v 10)))
(define-fun r_cmp ((t1 Int) (v1 Int) (t2 Int) (v2 Int)) Int
  (ite (= t1 t2)
    (ite (< v1 v2) -1 (ite (> v1 v2) 1 0))
    (ite (< t1 t2) -1 1)))
(assert (valid_r ta va))
(assert (valid_r tb vb))
(assert (valid_r tc vc))
(assert (or
  (not (= (r_cmp ta va ta va) 0))
  (not (= (r_cmp ta va tb vb) (- (r_cmp tb vb ta va))))
  (and (<= (r_cmp ta va tb vb) 0)
       (<= (r_cmp tb vb tc vc) 0)
       (> (r_cmp ta va tc vc) 0))
  ; Bounded: Error(0) <= a <= Ok(10)
  (> (r_cmp 0 0 ta va) 0)
  (> (r_cmp ta va 1 10) 0)))
(check-sat)
(pop)

; ---------------------------------------------------------------------------
; CHECK 4: Bastet_Result.Semigroup & Alt associativity over non-commutative Seq Int
; ---------------------------------------------------------------------------
(echo "CHECK_4_RESULT_SEMIGROUP_ALT")
(push)
(declare-const ta Int) (declare-const va (Seq Int))
(declare-const tb Int) (declare-const vb (Seq Int))
(declare-const tc Int) (declare-const vc (Seq Int))
(assert (or (= ta 0) (= ta 1)))
(assert (or (= tb 0) (= tb 1)))
(assert (or (= tc 0) (= tc 1)))
; Result.Semigroup.append
(define-fun rs_tag ((t1 Int) (t2 Int)) Int
  (ite (or (= t1 1) (= t2 1)) 1 0))
(define-fun rs_val ((t1 Int) (v1 (Seq Int)) (t2 Int) (v2 (Seq Int))) (Seq Int)
  (ite (and (= t1 1) (= t2 1)) (seq.++ v1 v2)
    (ite (= t2 1) v2 v1)))
; Result.Alt.alt: Error(_) <|> b = b, Ok(a) <|> _ = Ok(a)
(define-fun ra_tag ((t1 Int) (t2 Int)) Int
  (ite (= t1 0) t2 t1))
(define-fun ra_val ((t1 Int) (v1 (Seq Int)) (t2 Int) (v2 (Seq Int))) (Seq Int)
  (ite (= t1 0) v2 v1))
(assert (or
  ; Semigroup associativity
  (not (= (rs_tag (rs_tag ta tb) tc) (rs_tag ta (rs_tag tb tc))))
  (not (= (rs_val (rs_tag ta tb) (rs_val ta va tb vb) tc vc)
          (rs_val ta va (rs_tag tb tc) (rs_val tb vb tc vc))))
  ; Alt associativity
  (not (= (ra_tag (ra_tag ta tb) tc) (ra_tag ta (ra_tag tb tc))))
  (not (= (ra_val (ra_tag ta tb) (ra_val ta va tb vb) tc vc)
          (ra_val ta va (ra_tag tb tc) (ra_val tb vb tc vc))))))
(check-sat)
(pop)

; ---------------------------------------------------------------------------
; CHECK 5: Bastet_Result.Medial_Magma bicommutativity over Int.Subtractive.Medial_Magma
;   Inner op: sub(x, y) = x - y (lawful medial magma: (a-b)-(c-d) == (a-c)-(b-d))
;   Expects SAT (known bug: Error/Ok mixing swaps operands of non-commutative medial magma)
; ---------------------------------------------------------------------------
(echo "CHECK_5_RESULT_MEDIAL_MAGMA")
(push)
(declare-const ta Int) (declare-const va Int)
(declare-const tb Int) (declare-const vb Int)
(declare-const tc Int) (declare-const vc Int)
(declare-const td Int) (declare-const vd Int)
(assert (or (= ta 0) (= ta 1)))
(assert (or (= tb 0) (= tb 1)))
(assert (or (= tc 0) (= tc 1)))
(assert (or (= td 0) (= td 1)))
(define-fun rm_tag ((t1 Int) (t2 Int)) Int
  (ite (or (= t1 1) (= t2 1)) 1 0))
(define-fun rm_val ((t1 Int) (v1 Int) (t2 Int) (v2 Int)) Int
  (ite (and (= t1 1) (= t2 1)) (- v1 v2)
    (ite (= t2 1) v2 v1)))
(define-fun ab_t () Int (rm_tag ta tb))
(define-fun ab_v () Int (rm_val ta va tb vb))
(define-fun cd_t () Int (rm_tag tc td))
(define-fun cd_v () Int (rm_val tc vc td vd))
(define-fun ac_t () Int (rm_tag ta tc))
(define-fun ac_v () Int (rm_val ta va tc vc))
(define-fun bd_t () Int (rm_tag tb td))
(define-fun bd_v () Int (rm_val tb vb td vd))
(assert (or
  (not (= (rm_tag ab_t cd_t) (rm_tag ac_t bd_t)))
  (not (= (rm_val ab_t ab_v cd_t cd_v) (rm_val ac_t ac_v bd_t bd_v)))))
(check-sat)
(get-value (ta va tb vb tc vc td vd))
(pop)
