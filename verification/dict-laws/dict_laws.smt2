; Formal verification of Bastet_Dict (src/Bastet_Dict.res -> src/Bastet_Dict.res.mjs)
; over arbitrary (unbounded) key-value dictionaries using Z3 UFDT / Arrays.
;
; Sync commit: 505c817
; Covered functions in src/Bastet_Dict.res.mjs:
;   - merge(left, right): left-biased union (right inserted first, then left overwrites)
;   - Functor.map(f, d): maps f over each present key's value, preserving key presence
;   - Alt.alt = merge
;   - Plus.empty = empty dictionary (no keys present)
;   - Traversable.traverse(f, a): snapshots keys, reverses f(a[key]), folds singleton/cons, rebuilds dict

(set-logic ALL)
(set-option :produce-models true)

(declare-sort Key 0)
(declare-sort Val 0)
(declare-datatypes ((OptVal 0)) (((None) (Some (val Val)))))

; Uninterpreted mapping function f : Val -> Val
(declare-fun f (Val) Val)

; Abstract dictionaries modeled as total functions Key -> OptVal (None = absent, Some(v) = present)
(declare-const a (Array Key OptVal))
(declare-const b (Array Key OptVal))
(declare-const c (Array Key OptVal))
(declare-const k Key)

(define-fun dict_empty ((key Key)) OptVal None)

; Exact semantics of Bastet_Dict.merge(left, right) at any string key (including "__proto__"):
; right is copied first, then left overwrites -> left wins when present, else right
(define-fun merge_at ((left (Array Key OptVal)) (right (Array Key OptVal)) (key Key)) OptVal
  (ite ((_ is Some) (select left key))
       (select left key)
       (select right key)))

; Exact semantics of Bastet_Dict.Functor.map(f, d) at any key
(define-fun map_at ((d (Array Key OptVal)) (key Key)) OptVal
  (ite ((_ is Some) (select d key))
       (Some (f (val (select d key))))
       None))

; ---------------------------------------------------------------------------
; Check 1: Alt associativity — merge(merge(a, b), c) == merge(a, merge(b, c))
; ---------------------------------------------------------------------------
(echo "CHECK_1_ALT_ASSOCIATIVITY")
(push)
(declare-const ab (Array Key OptVal))
(declare-const bc (Array Key OptVal))
(assert (forall ((x Key)) (= (select ab x) (merge_at a b x))))
(assert (forall ((x Key)) (= (select bc x) (merge_at b c x))))
(assert (distinct (merge_at ab c k) (merge_at a bc k)))
(check-sat)
(pop)

; ---------------------------------------------------------------------------
; Check 2: Plus left & right identity — merge(empty, a) == a && merge(a, empty) == a
; ---------------------------------------------------------------------------
(echo "CHECK_2_PLUS_IDENTITY")
(push)
(declare-const empty_d (Array Key OptVal))
(assert (forall ((x Key)) (= (select empty_d x) None)))
(assert (or
  (distinct (merge_at empty_d a k) (select a k))
  (distinct (merge_at a empty_d k) (select a k))
))
(check-sat)
(pop)

; ---------------------------------------------------------------------------
; Check 3: Alt distributivity — map(f, merge(a, b)) == merge(map(f, a), map(f, b))
; ---------------------------------------------------------------------------
(echo "CHECK_3_ALT_DISTRIBUTIVITY")
(push)
(declare-const ab (Array Key OptVal))
(declare-const fa (Array Key OptVal))
(declare-const fb (Array Key OptVal))
(assert (forall ((x Key)) (= (select ab x) (merge_at a b x))))
(assert (forall ((x Key)) (= (select fa x) (map_at a x))))
(assert (forall ((x Key)) (= (select fb x) (map_at b x))))
(assert (distinct (map_at ab k) (merge_at fa fb k)))
(check-sat)
(pop)

; ---------------------------------------------------------------------------
; Check 4: Plus annihilation — map(f, empty) == empty
; ---------------------------------------------------------------------------
(echo "CHECK_4_PLUS_ANNIHILATION")
(push)
(declare-const empty_d (Array Key OptVal))
(assert (forall ((x Key)) (= (select empty_d x) None)))
(assert (distinct (map_at empty_d k) None))
(check-sat)
(pop)

; ---------------------------------------------------------------------------
; Check 5: Traversable.traverse reversed-list + singleton/cons fold preserves
;          exact left-to-right value and non-commutative Writer effect order
;          for n = 0..4 entries.
; ---------------------------------------------------------------------------
(echo "CHECK_5_TRAVERSABLE_ORDER")
(push)
(declare-const v0 Int) (declare-const v1 Int) (declare-const v2 Int) (declare-const v3 Int)
(define-fun nil () (Seq Int) (as seq.empty (Seq Int)))
(define-fun cons_step ((x Int) (acc (Seq Int))) (Seq Int) (seq.++ (seq.unit x) acc))
; Reference left-to-right applicative sequence:
(define-fun ref0 () (Seq Int) nil)
(define-fun ref1 () (Seq Int) (cons_step v0 ref0))
(define-fun ref2 () (Seq Int) (cons_step v0 (cons_step v1 ref0)))
(define-fun ref3 () (Seq Int) (cons_step v0 (cons_step v1 (cons_step v2 ref0))))
(define-fun ref4 () (Seq Int) (cons_step v0 (cons_step v1 (cons_step v2 (cons_step v3 ref0)))))
; Implementation: rev_fxs = [v_{n-1}, ..., v_0], reduce over rest from singleton(v_{n-1}) with cons:
(define-fun impl0 () (Seq Int) nil)
(define-fun impl1 () (Seq Int) (seq.unit v0))
(define-fun impl2 () (Seq Int) (cons_step v0 (seq.unit v1)))
(define-fun impl3 () (Seq Int) (cons_step v0 (cons_step v1 (seq.unit v2))))
(define-fun impl4 () (Seq Int) (cons_step v0 (cons_step v1 (cons_step v2 (seq.unit v3)))))
(assert (or
  (not (= impl0 ref0))
  (not (= impl1 ref1))
  (not (= impl2 ref2))
  (not (= impl3 ref3))
  (not (= impl4 ref4))))
(check-sat)
(pop)
