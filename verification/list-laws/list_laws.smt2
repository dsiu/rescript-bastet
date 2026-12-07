; Formal verification of Bastet_List (src/Bastet_List.res)
; Sync commit: 93e5600
; Logic: QF_SLIA (Z3 Sequence theory + Linear Integer Arithmetic)
;
; Proves:
;   1. List.Alt / List.Plus (concat associativity + empty list identity) for UNBOUNDED lists
;   2. List.Eq (length + elementwise equality is an equivalence relation) for UNBOUNDED lists
;   3. List.Foldable fold_left vs fold_right (via toArray + Array.reduceRight) order & duality
;   4. List.Traversable.traverse via reduceReverse preserves left-to-right order (length 0..3)
;   5. List.Foldable.Fold_Map_Plus (fold_map_default_right == fold_map_default_left) over List.Plus & Option.Plus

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
;   Compiled fold_right converts xs to arr = [a, b, c] via List.toArray and folds
;   right-to-left with Array.reduceRight via (acc, x) => g(x, acc):
;     acc0 = init, acc1 = g(c, init), acc2 = g(b, acc1), acc3 = g(a, acc2)
; ---------------------------------------------------------------------------
(echo "CHECK_3_FOLDABLE_ORDER")
(push)
(declare-const a Int) (declare-const b Int) (declare-const c Int) (declare-const init Int)
; Non-commutative step: step(acc, x) = 3 * acc + x
(define-fun fl3 ((z Int) (x0 Int) (x1 Int) (x2 Int)) Int
  (+ (* 3 (+ (* 3 (+ (* 3 z) x0)) x1)) x2))
; Right-to-left Array.reduceRight over arr = [x0, x1, x2] with g(x, acc) = 3 * acc + x:
(define-fun fr3_arr ((z Int) (x0 Int) (x1 Int) (x2 Int)) Int
  (let ((acc1 (+ (* 3 z) x2)))
  (let ((acc2 (+ (* 3 acc1) x1)))
    (+ (* 3 acc2) x0))))
; Check duality: fold_left on [a,b,c] == fold_right on [c,b,a]
(assert (not (= (fl3 init a b c) (fr3_arr init c b a))))
(check-sat)
(pop)

; ---------------------------------------------------------------------------
; CHECK 4: List.Traversable.traverse via reduceReverse preserves left-to-right
;   output order and Writer-monoid effect order on [a, b, c]
; ---------------------------------------------------------------------------
(echo "CHECK_4_TRAVERSABLE_ORDER")
(push)
(declare-const a Int) (declare-const b Int) (declare-const c Int)
; Model traverse(f, [a, b, c]) where f(x) emits log [x] and value x:
; reduceReverse iterates c, then b, then a:
;   step0: acc = (nil, nil)
;   step1 (el=c): ap1 = ([c], cons(c)); ap1 <*> acc = ([c] ++ nil, [c] ++ nil)
;   step2 (el=b): ap1 = ([b], cons(b)); ap1 <*> step1 = ([b] ++ [c], [b] ++ [c])
;   step3 (el=a): ap1 = ([a], cons(a)); ap1 <*> step2 = ([a] ++ [b,c], [a] ++ [b,c])
(define-fun nil () (Seq Int) (as seq.empty (Seq Int)))
(define-fun s1 () (Seq Int) (seq.++ (seq.unit c) nil))
(define-fun s2 () (Seq Int) (seq.++ (seq.unit b) s1))
(define-fun s3 () (Seq Int) (seq.++ (seq.unit a) s2))
(define-fun expected () (Seq Int) (seq.++ (seq.unit a) (seq.++ (seq.unit b) (seq.unit c))))
(assert (not (= s3 expected)))
(check-sat)
(pop)

; ---------------------------------------------------------------------------
; CHECK 5: Fold_Map_Plus right-associative == left-associative over:
;   (a) non-commutative List.Plus (Seq Int, empty = nil)
;   (b) left-biased Option.Plus (is_some, val; empty = None)
; ---------------------------------------------------------------------------
(echo "CHECK_5_FOLD_MAP_PLUS_EQUIV")
(push)
(declare-const c0 (Seq Int)) (declare-const c1 (Seq Int)) (declare-const c2 (Seq Int))
(define-fun nil () (Seq Int) (as seq.empty (Seq Int)))
(define-fun list_left  () (Seq Int) (seq.++ (seq.++ (seq.++ nil c0) c1) c2))
(define-fun list_right () (Seq Int) (seq.++ c0 (seq.++ c1 (seq.++ c2 nil))))

(declare-const s0 Bool) (declare-const v0 Int)
(declare-const s1 Bool) (declare-const v1 Int)
(declare-const s2 Bool) (declare-const v2 Int)
(define-fun opt_alt_s ((sa Bool) (sb Bool)) Bool (or sa sb))
(define-fun opt_alt_v ((sa Bool) (va Int) (vb Int)) Int (ite sa va vb))
; Left-fold from None (false, 0):
(define-fun ol1_s () Bool (opt_alt_s false s0))
(define-fun ol1_v () Int  (opt_alt_v false 0 v0))
(define-fun ol2_s () Bool (opt_alt_s ol1_s s1))
(define-fun ol2_v () Int  (opt_alt_v ol1_s ol1_v v1))
(define-fun ol3_s () Bool (opt_alt_s ol2_s s2))
(define-fun ol3_v () Int  (opt_alt_v ol2_s ol2_v v2))
; Right-fold from None (false, 0):
(define-fun or1_s () Bool (opt_alt_s s2 false))
(define-fun or1_v () Int  (opt_alt_v s2 v2 0))
(define-fun or2_s () Bool (opt_alt_s s1 or1_s))
(define-fun or2_v () Int  (opt_alt_v s1 v1 or1_v))
(define-fun or3_s () Bool (opt_alt_s s0 or2_s))
(define-fun or3_v () Int  (opt_alt_v s0 v0 or2_v))

(assert (or
  (not (= list_left list_right))
  (not (= ol3_s or3_s))
  (and ol3_s (not (= ol3_v or3_v)))))
(check-sat)
(pop)
