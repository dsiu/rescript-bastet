; Formal verification of Bastet_Result.Many_Valued_Logic
; (src/Bastet_Result.res -> src/Bastet_Result.res.mjs)
; using Z3 QF_LIA over 2-element (Bool) and 3-element (intermediate-element) sub-algebras.
;
; Sync commit: 93e5600
; Representation of Result<Ok, Error>:
;   tag in {0 (Error), 1 (Ok)}, val in [0, N] where 0 = bottom and N = top.
;   join/meet on same tag use max/min (linear chain Heyting algebra).
;   Quasireflexive_Eq: tag_a == tag_b
;   Quasireflexive_Ord (<=): tag_a <= tag_b
;   not(tag, val):
;     Ok(top) -> Error(bottom), Ok(bottom) -> Error(top),
;     Error(top) -> Ok(bottom), Error(bottom) -> Ok(top),
;     otherwise -> (tag, val)  [fallback `| a' => a'` at src/Bastet_Result.res:306]
;   implies(a, b) = join(not(a), b)

(set-logic QF_LIA)
(set-option :produce-models true)

(define-fun max2 ((x Int) (y Int)) Int (ite (>= x y) x y))
(define-fun min2 ((x Int) (y Int)) Int (ite (<= x y) x y))

; Join on Result<0..N, 0..N>
(define-fun join_tag ((ta Int) (tb Int)) Int (max2 ta tb))
(define-fun join_val ((ta Int) (va Int) (tb Int) (vb Int)) Int
  (ite (= ta tb) (max2 va vb) (ite (= ta 1) va vb)))

; Meet on Result<0..N, 0..N>
(define-fun meet_tag ((ta Int) (tb Int)) Int (min2 ta tb))
(define-fun meet_val ((ta Int) (va Int) (tb Int) (vb Int)) Int
  (ite (= ta tb) (min2 va vb) (ite (= ta 0) va vb)))

; Negation on Result<0..N, 0..N> (exact match to src/Bastet_Result.res:300-307)
(define-fun not_tag ((n Int) (t Int) (v Int)) Int
  (ite (or (= v 0) (= v n)) (- 1 t) t))
(define-fun not_val ((n Int) (t Int) (v Int)) Int
  (ite (= v n) 0 (ite (= v 0) n v)))

; Implies(a, b) = join(not(a), b)
(define-fun imp_tag ((n Int) (ta Int) (va Int) (tb Int) (vb Int)) Int
  (join_tag (not_tag n ta va) tb))
(define-fun imp_val ((n Int) (ta Int) (va Int) (tb Int) (vb Int)) Int
  (join_val (not_tag n ta va) (not_val n ta va) tb vb))

; ---------------------------------------------------------------------------
; Check 1: Bounded_Distributive_Lattice laws under STRICT equality (N = 2, 3-element chain)
; (commutativity, associativity, absorption, distributivity, top/bottom identity)
; ---------------------------------------------------------------------------
(echo "CHECK_1_LATTICE_STRICT")
(push)
(declare-const ta Int) (declare-const va Int)
(declare-const tb Int) (declare-const vb Int)
(declare-const tc Int) (declare-const vc Int)
(assert (and (<= 0 ta) (<= ta 1) (<= 0 va) (<= va 2)))
(assert (and (<= 0 tb) (<= tb 1) (<= 0 vb) (<= vb 2)))
(assert (and (<= 0 tc) (<= tc 1) (<= 0 vc) (<= vc 2)))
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
  ; Absorption: join(a, meet(a, b)) == a and meet(a, join(a, b)) == a
  (= (join_tag ta (meet_tag ta tb)) ta)
  (= (join_val ta va (meet_tag ta tb) (meet_val ta va tb vb)) va)
  (= (meet_tag ta (join_tag ta tb)) ta)
  (= (meet_val ta va (join_tag ta tb) (join_val ta va tb vb)) va)
  ; Distributivity: meet(a, join(b, c)) == join(meet(a, b), meet(a, c))
  (= (meet_tag ta (join_tag tb tc)) (join_tag (meet_tag ta tb) (meet_tag ta tc)))
  (= (meet_val ta va (join_tag tb tc) (join_val tb vb tc vc))
     (join_val (meet_tag ta tb) (meet_val ta va tb vb) (meet_tag ta tc) (meet_val ta va tc vc)))
  ; Bounded identity: join(a, Error(0)) == a and meet(a, Ok(2)) == a
  (= (join_tag ta 0) ta) (= (join_val ta va 0 0) va)
  (= (meet_tag ta 1) ta) (= (meet_val ta va 1 2) va)
)))
(check-sat)
(pop)

; ---------------------------------------------------------------------------
; Check 2: Heyting_Algebra + Boolean_Algebra laws for 2-element sub-algebras (N = 1, Bool)
; under Quasireflexive_Eq / Quasireflexive_Ord
; ---------------------------------------------------------------------------
(echo "CHECK_2_HEYTING_BOOL_2ELEM")
(push)
(declare-const ta Int) (declare-const va Int)
(declare-const tb Int) (declare-const vb Int)
(declare-const tc Int) (declare-const vc Int)
(assert (and (<= 0 ta) (<= ta 1) (<= 0 va) (<= va 1)))
(assert (and (<= 0 tb) (<= tb 1) (<= 0 vb) (<= vb 1)))
(assert (and (<= 0 tc) (<= tc 1) (<= 0 vc) (<= vc 1)))
(assert (not (and
  ; pseudocomplement: not(a) == implies(a, bottom) under Quasireflexive_Eq
  (= (not_tag 1 ta va) (imp_tag 1 ta va 0 0))
  ; relative_pseudocomplement: (meet(c, a) <= b) <=> (c <= implies(a, b))
  (= (<= (meet_tag tc ta) tb) (<= tc (imp_tag 1 ta va tb vb)))
  ; excluded_middle: join(a, not(a)) == top under Quasireflexive_Eq
  (= (join_tag ta (not_tag 1 ta va)) 1)
)))
(check-sat)
(pop)

; ---------------------------------------------------------------------------
; Check 3: Heyting_Algebra.relative_pseudocomplement for 3-element sub-algebras (N = 2)
; Expected on commit 93e5600: SAT (FINDING due to fallback `| a' => a'` in `not`)
; ---------------------------------------------------------------------------
(echo "CHECK_3_HEYTING_RESIDUATION_3ELEM")
(push)
(declare-const ta Int) (declare-const va Int)
(declare-const tb Int) (declare-const vb Int)
(declare-const tc Int) (declare-const vc Int)
(assert (and (<= 0 ta) (<= ta 1) (<= 0 va) (<= va 2)))
(assert (and (<= 0 tb) (<= tb 1) (<= 0 vb) (<= vb 2)))
(assert (and (<= 0 tc) (<= tc 1) (<= 0 vc) (<= vc 2)))
(assert (distinct (<= (meet_tag tc ta) tb) (<= tc (imp_tag 2 ta va tb vb))))
(check-sat)
(get-value (ta va tb vb tc vc))
(pop)

; ---------------------------------------------------------------------------
; Check 4: Boolean_Algebra.excluded_middle for 3-element sub-algebras (N = 2)
; Expected on commit 93e5600: SAT (FINDING at Error(1) due to fallback `| a' => a'` in `not`)
; ---------------------------------------------------------------------------
(echo "CHECK_4_EXCLUDED_MIDDLE_3ELEM")
(push)
(declare-const ta Int) (declare-const va Int)
(assert (and (<= 0 ta) (<= ta 1) (<= 0 va) (<= va 2)))
(assert (distinct (join_tag ta (not_tag 2 ta va)) 1))
(check-sat)
(get-value (ta va))
(pop)
