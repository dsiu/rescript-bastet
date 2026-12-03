; Formal verification of Bastet_Dict (src/Bastet_Dict.res -> src/Bastet_Dict.res.mjs)
; over arbitrary (unbounded) key-value dictionaries using Z3 UFDT / Arrays.
;
; Sync commit: 93e5600
; Covered functions in src/Bastet_Dict.res.mjs:
;   - merge(left, right): left-biased union (right inserted first, then left overwrites)
;   - Functor.map(f, d): maps f over each present key's value, preserving key presence
;   - Alt.alt = merge
;   - Plus.empty = empty dictionary (no keys present)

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

; Exact semantics of Bastet_Dict.merge(left, right) at any key (for normal non-__proto__ keys):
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
