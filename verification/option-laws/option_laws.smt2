; Formal verification of Bastet_Option (src/Bastet_Option.res)
; Sync commit: 93e5600
; Logic: QF_LIA
;
; Models option<Int> as (tag, val) with tag in {0 (None), 1 (Some)}.
; Canonically None has val = 0.

(set-logic QF_LIA)

(define-fun valid_opt ((t Int) (v Int)) Bool
  (and (or (= t 0) (= t 1))
       (=> (= t 0) (= v 0))))

(define-fun opt_eq ((ta Int) (va Int) (tb Int) (vb Int)) Bool
  (and (= ta tb)
       (=> (= ta 1) (= va vb))))

; Bastet_Option.Ord.compare: -1 = less_than, 0 = equal_to, 1 = greater_than
(define-fun opt_cmp ((ta Int) (va Int) (tb Int) (vb Int)) Int
  (ite (= ta 0)
    (ite (= tb 0) 0 -1)
    (ite (= tb 0) 1
      (ite (< va vb) -1 (ite (> va vb) 1 0)))))

; Bastet_Option.Magma/Semigroup/Monoid/Quasigroup/Loop.append over (Int, +)
(define-fun opt_add_tag ((ta Int) (tb Int)) Int
  (ite (and (= ta 0) (= tb 0)) 0 1))

(define-fun opt_add_val ((ta Int) (va Int) (tb Int) (vb Int)) Int
  (ite (= ta 0)
    (ite (= tb 0) 0 vb)
    (ite (= tb 0) va (+ va vb))))

; Bastet_Option.Alt.alt
(define-fun opt_alt_tag ((ta Int) (tb Int)) Int
  (ite (= ta 1) 1 tb))

(define-fun opt_alt_val ((ta Int) (va Int) (tb Int) (vb Int)) Int
  (ite (= ta 1) va vb))

; ---------------------------------------------------------------------------
; CHECK 1: Option.Ord & Option.Eq total order laws
; ---------------------------------------------------------------------------
(echo "CHECK_1_ORD_EQ")
(push)
(declare-const ta Int) (declare-const va Int)
(declare-const tb Int) (declare-const vb Int)
(declare-const tc Int) (declare-const vc Int)
(assert (valid_opt ta va))
(assert (valid_opt tb vb))
(assert (valid_opt tc vc))
(assert (or
  ; Reflexivity
  (not (= (opt_cmp ta va ta va) 0))
  ; Eq <-> compare == 0 consistency
  (not (= (opt_eq ta va tb vb) (= (opt_cmp ta va tb vb) 0)))
  ; Antisymmetry: cmp(a,b) == -cmp(b,a)
  (not (= (opt_cmp ta va tb vb) (- (opt_cmp tb vb ta va))))
  ; Transitivity of <=
  (and (<= (opt_cmp ta va tb vb) 0)
       (<= (opt_cmp tb vb tc vc) 0)
       (> (opt_cmp ta va tc vc) 0))))
(check-sat)
(pop)

; ---------------------------------------------------------------------------
; CHECK 2: Option.Monoid / Semigroup laws (associativity + identity)
; ---------------------------------------------------------------------------
(echo "CHECK_2_MONOID")
(push)
(declare-const ta Int) (declare-const va Int)
(declare-const tb Int) (declare-const vb Int)
(declare-const tc Int) (declare-const vc Int)
(assert (valid_opt ta va))
(assert (valid_opt tb vb))
(assert (valid_opt tc vc))
(assert (or
  ; Left identity: None <:> a == a
  (not (opt_eq (opt_add_tag 0 ta) (opt_add_val 0 0 ta va) ta va))
  ; Right identity: a <:> None == a
  (not (opt_eq (opt_add_tag ta 0) (opt_add_val ta va 0 0) ta va))
  ; Associativity: (a <:> b) <:> c == a <:> (b <:> c)
  (not (opt_eq
    (opt_add_tag (opt_add_tag ta tb) tc)
    (opt_add_val (opt_add_tag ta tb) (opt_add_val ta va tb vb) tc vc)
    (opt_add_tag ta (opt_add_tag tb tc))
    (opt_add_val ta va (opt_add_tag tb tc) (opt_add_val tb vb tc vc))))))
(check-sat)
(pop)

; ---------------------------------------------------------------------------
; CHECK 3: Option.Alt / Plus laws (associativity + identity)
; ---------------------------------------------------------------------------
(echo "CHECK_3_ALT_PLUS")
(push)
(declare-const ta Int) (declare-const va Int)
(declare-const tb Int) (declare-const vb Int)
(declare-const tc Int) (declare-const vc Int)
(assert (valid_opt ta va))
(assert (valid_opt tb vb))
(assert (valid_opt tc vc))
(assert (or
  ; Left identity: None <|> a == a
  (not (opt_eq (opt_alt_tag 0 ta) (opt_alt_val 0 0 ta va) ta va))
  ; Right identity: a <|> None == a
  (not (opt_eq (opt_alt_tag ta 0) (opt_alt_val ta va 0 0) ta va))
  ; Associativity: (a <|> b) <|> c == a <|> (b <|> c)
  (not (opt_eq
    (opt_alt_tag (opt_alt_tag ta tb) tc)
    (opt_alt_val (opt_alt_tag ta tb) (opt_alt_val ta va tb vb) tc vc)
    (opt_alt_tag ta (opt_alt_tag tb tc))
    (opt_alt_val ta va (opt_alt_tag tb tc) (opt_alt_val tb vb tc vc))))))
(check-sat)
(pop)

; ---------------------------------------------------------------------------
; CHECK 4: Option.Quasigroup / Loop cancellativity over Int.Additive
; Expects SAT (known bug: Some(a) <:> Some(0) == Some(a) == Some(a) <:> None)
; ---------------------------------------------------------------------------
(echo "CHECK_4_QUASIGROUP_CANCELLATIVE")
(push)
(declare-const ta Int) (declare-const va Int)
(declare-const tb Int) (declare-const vb Int)
(declare-const tc Int) (declare-const vc Int)
(assert (valid_opt ta va))
(assert (valid_opt tb vb))
(assert (valid_opt tc vc))
(assert (or
  (and (opt_eq (opt_add_tag ta tb) (opt_add_val ta va tb vb)
               (opt_add_tag ta tc) (opt_add_val ta va tc vc))
       (not (opt_eq tb vb tc vc)))
  (and (opt_eq (opt_add_tag tb ta) (opt_add_val tb vb ta va)
               (opt_add_tag tc ta) (opt_add_val tc vc ta va))
       (not (opt_eq tb vb tc vc)))))
(check-sat)
(get-value (ta va tb vb tc vc))
(pop)
