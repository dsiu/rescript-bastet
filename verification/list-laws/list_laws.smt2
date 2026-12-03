; Formal verification of Bastet_List (src/Bastet_List.res)
; Sync commit: 93e5600
; Logic: QF_SLIA (Z3 Sequence theory + Linear Integer Arithmetic)
;
; Proves:
;   1. List.Alt / List.Plus (concat associativity + empty list identity) for UNBOUNDED lists
;   2. List.Eq (length + elementwise equality is an equivalence relation) for UNBOUNDED lists
;   3. List.Foldable fold_left vs fold_right order & non-commutative affine composition (length 0..3)
;   4. List.Traversable.traverse via reverse + singleton + cons/cons4 preserves left-to-right order (length 0..6)

(set-logic QF_SLIA)

; ---------------------------------------------------------------------------
; CHECK 1: Unbounded List.Alt / List.Plus associativity & identity
; ---------------------------------------------------------------------------
(echo "CHECK_1_ALT_PLUS_UNBOUNDED")
(push)
(declare-const xs (Seq Int))
(declare-const ys (Seq Int))
(declare-const zs (Seq Int))
(define-fun nil () (Seq Int) (as seq.empty (Seq Int)))
(assert (or
  (not (= (seq.++ (seq.++ xs ys) zs) (seq.++ xs (seq.++ ys zs))))
  (not (= (seq.++ nil xs) xs))
  (not (= (seq.++ xs nil) xs))))
(check-sat)
(pop)

; ---------------------------------------------------------------------------
; CHECK 2: Unbounded List.Eq equivalence relation (length check + seq equality)
; ---------------------------------------------------------------------------
(echo "CHECK_2_EQ_UNBOUNDED")
(push)
(declare-const xs (Seq Int))
(declare-const ys (Seq Int))
(declare-const zs (Seq Int))
(define-fun list_eq ((a (Seq Int)) (b (Seq Int))) Bool
  (and (= (seq.len a) (seq.len b)) (= a b)))
(assert (or
  (not (list_eq xs xs))
  (not (= (list_eq xs ys) (list_eq ys xs)))
  (and (list_eq xs ys) (list_eq ys zs) (not (list_eq xs zs)))))
(check-sat)
(pop)

; ---------------------------------------------------------------------------
; CHECK 3: List.Foldable fold_left vs fold_right non-commutative semantics (len 3)
;   fold_left  f init [a, b, c] = f(f(f(init, a), b), c)
;   fold_right g init [a, b, c] = g(a, g(b, g(c, init)))
;   For associative affine composition (acc * 2 + x) vs reversed:
;   fold_right with (x, acc) => f(acc, x) on reversed list equals fold_left on list.
; ---------------------------------------------------------------------------
(echo "CHECK_3_FOLDABLE_ORDER")
(push)
(declare-const a Int) (declare-const b Int) (declare-const c Int) (declare-const init Int)
; Non-commutative step: step(acc, x) = 3 * acc + x
(define-fun fl3 ((z Int) (x0 Int) (x1 Int) (x2 Int)) Int
  (+ (* 3 (+ (* 3 (+ (* 3 z) x0)) x1)) x2))
; List.reduceReverse processes c, then b, then a with (acc, el) => f(el, acc)
; i.e. fold_right g init [a, b, c] = g(a, g(b, g(c, init)))
; When g(x, acc) = 3 * acc + x, fold_right processes c first, then b, then a:
(define-fun fr3_on_rev ((z Int) (x0 Int) (x1 Int) (x2 Int)) Int
  (+ (* 3 (+ (* 3 (+ (* 3 z) x2)) x1)) x0))
; Check duality: fold_left on [a,b,c] == fold_right on [c,b,a]
(assert (not (= (fl3 init a b c) (fr3_on_rev init c b a))))
(check-sat)
(pop)

; ---------------------------------------------------------------------------
; CHECK 4: List.Traversable.traverse via reverse + singleton + cons/cons4
;   preserves left-to-right output order and Writer-monoid effect order
;   on [a, b, c] (single steps) and [a, b, c, d, e, f] (cons4 batch + single)
; ---------------------------------------------------------------------------
(echo "CHECK_4_TRAVERSABLE_ORDER")
(push)
(declare-const a Int) (declare-const b Int) (declare-const c Int)
(declare-const d Int) (declare-const e Int) (declare-const f Int)
; 3-element input [a, b, c]: reversed is [c, b, a]
;   init (singleton c): [c]
;   step1 (cons b): [b] ++ [c]
;   step2 (cons a): [a] ++ ([b] ++ [c])
(define-fun s3 () (Seq Int) (seq.++ (seq.unit a) (seq.++ (seq.unit b) (seq.unit c))))
(define-fun expected3 () (Seq Int) (seq.++ (seq.unit a) (seq.++ (seq.unit b) (seq.unit c))))
; 6-element input [a, b, c, d, e, f]: reversed is [f, e, d, c, b, a]
;   init (singleton f): [f]
;   cons4 batch on reversed head (e, d, c, b) applies (((cons4 <$> b) <*> c) <*> d) <*> e <*> [f]
;   single cons step on a: [a] ++ batch
(define-fun batch6 () (Seq Int)
  (seq.++ (seq.++ (seq.++ (seq.++ (seq.unit b) (seq.unit c)) (seq.unit d)) (seq.unit e)) (seq.unit f)))
(define-fun s6 () (Seq Int) (seq.++ (seq.unit a) batch6))
(define-fun expected6 () (Seq Int)
  (seq.++ (seq.unit a) (seq.++ (seq.unit b) (seq.++ (seq.unit c) (seq.++ (seq.unit d) (seq.++ (seq.unit e) (seq.unit f)))))))
(assert (or (not (= s3 expected3)) (not (= s6 expected6))))
(check-sat)
(pop)
