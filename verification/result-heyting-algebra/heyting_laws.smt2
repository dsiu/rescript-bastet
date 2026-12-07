; Formal verification of Bastet_Result.Many_Valued_Logic
; (src/Bastet_Result.res -> src/Bastet_Result.res.mjs)
; using Z3 QF_LIA over arbitrary finite chain sub-algebras (n_ok >= 0, n_err >= 0)
; and nested H8 = Heyting_Algebra(H4, H4).
;
; Sync commit: ef46cf8 (plus fix/result-heyting-algebra)
; Representation of Result<Ok, Error>:
;   tag in {0 (Error), 1 (Ok)}
;   val in [0, n_ok] when tag = 1 (0 = Ok.bottom, n_ok = Ok.top)
;   val in [0, n_err] when tag = 0 (0 = Error.bottom, n_err = Error.top)
;   join/meet on same tag use max/min (linear chain Heyting algebra).
;   Quasireflexive_Eq: tag_a == tag_b
;   Quasireflexive_Ord (<=): tag_a <= tag_b
;   Strict lattice order (<=_L): tag_a < tag_b or (tag_a == tag_b and val_a <= val_b)
;   not(tag, val) (exact match to src/Bastet_Result.res:294-302):
;     Ok(a') if Ok.eq(a', Ok.top)          => Error(Error.bottom)
;     Ok(a') if Ok.eq(a', Ok.bottom)       => Error(Error.top)
;     Ok(_)                                => Error(Error.bottom)
;     Error(a') if Error.eq(a', Error.bottom) => Ok(Ok.top)
;     Error(a') if Error.eq(a', Error.top)    => Ok(Ok.bottom)
;     Error(_)                             => Ok(Ok.top)
;   implies(a, b) = join(not(a), b)

(set-logic QF_LIA)
(set-option :produce-models true)

(define-fun max2 ((x Int) (y Int)) Int (ite (>= x y) x y))
(define-fun min2 ((x Int) (y Int)) Int (ite (<= x y) x y))

(define-fun in_dom ((n_ok Int) (n_err Int) (t Int) (v Int)) Bool
  (or (and (= t 0) (<= 0 v) (<= v n_err))
      (and (= t 1) (<= 0 v) (<= v n_ok))))

; Strict ordinal-sum lattice order: (ta, va) <=_L (tb, vb)
(define-fun lat_le ((ta Int) (va Int) (tb Int) (vb Int)) Bool
  (or (< ta tb) (and (= ta tb) (<= va vb))))

; Join on Result<0..n_ok, 0..n_err>
(define-fun join_tag ((ta Int) (tb Int)) Int (max2 ta tb))
(define-fun join_val ((ta Int) (va Int) (tb Int) (vb Int)) Int
  (ite (= ta tb) (max2 va vb) (ite (= ta 1) va vb)))

; Meet on Result<0..n_ok, 0..n_err>
(define-fun meet_tag ((ta Int) (tb Int)) Int (min2 ta tb))
(define-fun meet_val ((ta Int) (va Int) (tb Int) (vb Int)) Int
  (ite (= ta tb) (min2 va vb) (ite (= ta 0) va vb)))

; Negation on Result<0..n_ok, 0..n_err> with strict sub-algebra eq (exact match to src/Bastet_Result.res:294-301)
(define-fun not_tag ((t Int)) Int (- 1 t))
(define-fun not_val ((n_ok Int) (n_err Int) (t Int) (v Int)) Int
  (ite (= t 1)
    (ite (or (= v n_ok) (not (= v 0))) 0 n_err)
    (ite (or (= v 0) (not (= v n_err))) n_ok 0)))

; Implies(a, b) = join(not(a), b)
(define-fun imp_tag ((ta Int) (tb Int)) Int
  (join_tag (not_tag ta) tb))
(define-fun imp_val ((n_ok Int) (n_err Int) (ta Int) (va Int) (tb Int) (vb Int)) Int
  (join_val (not_tag ta) (not_val n_ok n_err ta va) tb vb))

; Nested H8 = Heyting_Algebra(H4, H4) where inner H4.eq is Quasireflexive_Eq:
;   H4 elements: 0 = Error(false) (bottom), 1 = Error(true), 2 = Ok(false), 3 = Ok(true) (top)
;   H4.eq(x, y) <=> (x >= 2) == (y >= 2)
(define-fun h4_eq ((x Int) (y Int)) Bool (= (>= x 2) (>= y 2)))
(define-fun not_h8_tag ((t Int)) Int (- 1 t))
(define-fun not_h8_val ((t Int) (v Int)) Int
  (ite (= t 1)
    (ite (or (h4_eq v 3) (not (h4_eq v 0))) 0 3)
    (ite (or (h4_eq v 0) (not (h4_eq v 3))) 3 0)))
(define-fun imp_h8_tag ((ta Int) (tb Int)) Int
  (join_tag (not_h8_tag ta) tb))
(define-fun imp_h8_val ((ta Int) (va Int) (tb Int) (vb Int)) Int
  (join_val (not_h8_tag ta) (not_h8_val ta va) tb vb))

; ---------------------------------------------------------------------------
; Check 1: Bounded_Distributive_Lattice laws under STRICT equality (arbitrary n_ok >= 0, n_err >= 0)
; (commutativity, associativity, absorption, distributivity, top/bottom identity)
; ---------------------------------------------------------------------------
(echo "CHECK_1_LATTICE_STRICT")
(push)
(declare-const n_ok Int) (declare-const n_err Int)
(declare-const ta Int) (declare-const va Int)
(declare-const tb Int) (declare-const vb Int)
(declare-const tc Int) (declare-const vc Int)
(assert (and (>= n_ok 0) (>= n_err 0)))
(assert (in_dom n_ok n_err ta va))
(assert (in_dom n_ok n_err tb vb))
(assert (in_dom n_ok n_err tc vc))
(assert (not (and
  ; Join commutativity
  (= (join_tag ta tb) (join_tag tb ta))
  (= (join_val ta va tb vb) (join_val tb vb ta va))
  ; Meet commutativity
  (= (meet_tag ta tb) (meet_tag tb ta))
  (= (meet_val ta va tb vb) (meet_val tb vb ta va))
  ; Join associativity
  (= (join_tag (join_tag ta tb) tc) (join_tag ta (join_tag tb tc)))
  (= (join_val (join_tag ta tb) (join_val ta va tb vb) tc vc)
     (join_val ta va (join_tag tb tc) (join_val tb vb tc vc)))
  ; Meet associativity
  (= (meet_tag (meet_tag ta tb) tc) (meet_tag ta (meet_tag tb tc)))
  (= (meet_val (meet_tag ta tb) (meet_val ta va tb vb) tc vc)
     (meet_val ta va (meet_tag tb tc) (meet_val tb vb tc vc)))
  ; Absorption: join(a, meet(a, b)) == a and meet(a, join(a, b)) == a
  (= (join_tag ta (meet_tag ta tb)) ta)
  (= (join_val ta va (meet_tag ta tb) (meet_val ta va tb vb)) va)
  (= (meet_tag ta (join_tag ta tb)) ta)
  (= (meet_val ta va (join_tag ta tb) (join_val ta va tb vb)) va)
  ; Distributivity: meet(a, join(b, c)) == join(meet(a, b), meet(a, c))
  (= (meet_tag ta (join_tag tb tc)) (join_tag (meet_tag ta tb) (meet_tag ta tc)))
  (= (meet_val ta va (join_tag tb tc) (join_val tb vb tc vc))
     (join_val (meet_tag ta tb) (meet_val ta va tb vb) (meet_tag ta tc) (meet_val ta va tc vc)))
  ; Bounded identity: join(a, Error(0)) == a and meet(a, Ok(n_ok)) == a
  (= (join_tag ta 0) ta) (= (join_val ta va 0 0) va)
  (= (meet_tag ta 1) ta) (= (meet_val ta va 1 n_ok) va)
)))
(check-sat)
(pop)

; ---------------------------------------------------------------------------
; Check 2: Heyting_Algebra, Involutive_Heyting_Algebra (strict), and Boolean_Algebra
; laws for 2-element sub-algebras (n_ok = 1, n_err = 1, Bool)
; ---------------------------------------------------------------------------
(echo "CHECK_2_HEYTING_BOOL_2ELEM")
(push)
(declare-const ta Int) (declare-const va Int)
(declare-const tb Int) (declare-const vb Int)
(declare-const tc Int) (declare-const vc Int)
(assert (in_dom 1 1 ta va))
(assert (in_dom 1 1 tb vb))
(assert (in_dom 1 1 tc vc))
(assert (not (and
  ; pseudocomplement (strict): not(a) == implies(a, bottom)
  (= (not_tag ta) (imp_tag ta 0))
  (= (not_val 1 1 ta va) (imp_val 1 1 ta va 0 0))
  ; relative_pseudocomplement: (meet(c, a) <= b) <=> (c <= implies(a, b)) under Quasireflexive_Ord
  (= (<= (meet_tag tc ta) tb) (<= tc (imp_tag ta tb)))
  ; involution (strict for 2-element sub-algebras): not(not(a)) == a
  (= (not_tag (not_tag ta)) ta)
  (= (not_val 1 1 (not_tag ta) (not_val 1 1 ta va)) va)
  ; excluded_middle: join(a, not(a)) == top under Quasireflexive_Eq
  (= (join_tag ta (not_tag ta)) 1)
)))
(check-sat)
(pop)

; ---------------------------------------------------------------------------
; Check 3: Heyting_Algebra laws for arbitrary chain sub-algebras (n_ok >= 0, n_err >= 0)
; (strict pseudocomplement, Quasireflexive_Ord relative_pseudocomplement, strict lattice antitonicity of not)
; Expected: UNSAT (proven exhaustively)
; ---------------------------------------------------------------------------
(echo "CHECK_3_HEYTING_RESIDUATION_UNBOUNDED")
(push)
(declare-const n_ok Int) (declare-const n_err Int)
(declare-const ta Int) (declare-const va Int)
(declare-const tb Int) (declare-const vb Int)
(declare-const tc Int) (declare-const vc Int)
(assert (and (>= n_ok 0) (>= n_err 0)))
(assert (in_dom n_ok n_err ta va))
(assert (in_dom n_ok n_err tb vb))
(assert (in_dom n_ok n_err tc vc))
(assert (not (and
  ; pseudocomplement (strict): not(a) == implies(a, bottom)
  (= (not_tag ta) (imp_tag ta 0))
  (= (not_val n_ok n_err ta va) (imp_val n_ok n_err ta va 0 0))
  ; relative_pseudocomplement: (meet(c, a) <= b) <=> (c <= implies(a, b)) under Quasireflexive_Ord
  (= (<= (meet_tag tc ta) tb) (<= tc (imp_tag ta tb)))
  ; antitonicity of not under strict lattice order: a <=_L b => not(b) <=_L not(a)
  (=> (lat_le ta va tb vb)
      (lat_le (not_tag tb) (not_val n_ok n_err tb vb) (not_tag ta) (not_val n_ok n_err ta va)))
)))
(check-sat)
(pop)

; ---------------------------------------------------------------------------
; Check 4: Boolean_Algebra.excluded_middle and Involutive_Heyting_Algebra.involution
; under Quasireflexive_Eq for arbitrary chain sub-algebras (n_ok >= 0, n_err >= 0)
; Expected: UNSAT (proven exhaustively)
; ---------------------------------------------------------------------------
(echo "CHECK_4_EXCLUDED_MIDDLE_INVOLUTION_UNBOUNDED")
(push)
(declare-const n_ok Int) (declare-const n_err Int)
(declare-const ta Int) (declare-const va Int)
(assert (and (>= n_ok 0) (>= n_err 0)))
(assert (in_dom n_ok n_err ta va))
(assert (not (and
  ; excluded_middle: join(a, not(a)) == top under Quasireflexive_Eq
  (= (join_tag ta (not_tag ta)) 1)
  ; involution: not(not(a)) == a under Quasireflexive_Eq
  (= (not_tag (not_tag ta)) ta)
)))
(check-sat)
(pop)

; ---------------------------------------------------------------------------
; Check 5: Nested H8 = Heyting_Algebra(H4, H4) with inner Quasireflexive_Eq
; Proves strict pseudocomplement, Quasireflexive_Ord relative_pseudocomplement,
; Quasireflexive_Eq excluded_middle, involution under both Quasireflexive_Eq and Result.Eq(H4, H4),
; and strict lattice antitonicity of not.
; Expected: UNSAT (proven exhaustively)
; ---------------------------------------------------------------------------
(echo "CHECK_5_NESTED_H8")
(push)
(declare-const ta Int) (declare-const va Int)
(declare-const tb Int) (declare-const vb Int)
(declare-const tc Int) (declare-const vc Int)
(assert (in_dom 3 3 ta va))
(assert (in_dom 3 3 tb vb))
(assert (in_dom 3 3 tc vc))
(assert (not (and
  ; pseudocomplement (strict): not(a) == implies(a, bottom)
  (= (not_h8_tag ta) (imp_h8_tag ta 0))
  (= (not_h8_val ta va) (imp_h8_val ta va 0 0))
  ; relative_pseudocomplement: (meet(c, a) <= b) <=> (c <= implies(a, b)) under Quasireflexive_Ord
  (= (<= (meet_tag tc ta) tb) (<= tc (imp_h8_tag ta tb)))
  ; excluded_middle under Quasireflexive_Eq
  (= (join_tag ta (not_h8_tag ta)) 1)
  ; involution under Result.Eq(H4, H4) (and therefore also under Quasireflexive_Eq)
  (= (not_h8_tag (not_h8_tag ta)) ta)
  (h4_eq (not_h8_val (not_h8_tag ta) (not_h8_val ta va)) va)
  ; antitonicity of not under strict lattice order
  (=> (lat_le ta va tb vb)
      (lat_le (not_h8_tag tb) (not_h8_val tb vb) (not_h8_tag ta) (not_h8_val ta va)))
)))
(check-sat)
(pop)
