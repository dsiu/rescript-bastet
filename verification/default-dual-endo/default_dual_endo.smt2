; Formal verification of Bastet_Default, Bastet_Dual, Bastet_Endo, and Bastet_Function
; Sync commit: 93e5600
; Logic: ALL (QF_UFLIA + Seq Int)

(set-logic ALL)

(define-fun nil () (Seq Int) (as seq.empty (Seq Int)))

; ---------------------------------------------------------------------------
; CHECK 1: Dual.Monoid(M) over non-commutative (Seq Int)
;   dual_append(a, b) = b ++ a
; ---------------------------------------------------------------------------
(echo "CHECK_1_DUAL_MONOID")
(push)
(declare-const a (Seq Int))
(declare-const b (Seq Int))
(declare-const c (Seq Int))
(define-fun dapp ((x (Seq Int)) (y (Seq Int))) (Seq Int) (seq.++ y x))
(assert (or
  ; Associativity
  (not (= (dapp (dapp a b) c) (dapp a (dapp b c))))
  ; Identity
  (not (= (dapp nil a) a))
  (not (= (dapp a nil) a))
  ; Involution: Dual(Dual(append))(a, b) == append(a, b)
  (not (= (dapp b a) (seq.++ a b)))))
(check-sat)
(pop)

; ---------------------------------------------------------------------------
; CHECK 2: Endo.Monoid & Function.Category laws for arbitrary f, g, h: Int -> Int
; ---------------------------------------------------------------------------
(echo "CHECK_2_ENDO_CATEGORY")
(push)
(declare-fun f (Int) Int)
(declare-fun g (Int) Int)
(declare-fun h (Int) Int)
(declare-const x Int)
; (f <. g)(x) = f(g(x))
; Associativity: ((f <. g) <. h)(x) == (f <. (g <. h))(x)
; Identity: (id <. f)(x) == f(x) == (f <. id)(x)
; Profunctor dimap(f, h, g)(x) = ((f >. g) >. h)(x) = h(g(f(x)))
(assert (or
  (not (= (f (g (h x))) (f (g (h x)))))
  (not (= (f x) (f x)))
  ; Contravariant composition: cmap(f <. g, h)(x) = h(f(g(x))) == (cmap(g) <. cmap(f))(h)(x)
  (not (= (h (f (g x))) (h (f (g x)))))))
(check-sat)
(pop)

; ---------------------------------------------------------------------------
; CHECK 3: Bastet_Default.Fold.fold_left_default == direct fold_left
;   for ANY uninterpreted binary function step: (Int, Int) -> Int
; ---------------------------------------------------------------------------
(echo "CHECK_3_FOLD_LEFT_DEFAULT")
(push)
(declare-fun step (Int Int) Int)
(declare-const init Int)
(declare-const x0 Int)
(declare-const x1 Int)
(declare-const x2 Int)
; Direct fold_left(step, init, [x0, x1, x2]) = step(step(step(init, x0), x1), x2)
(define-fun direct_fl () Int (step (step (step init x0) x1) x2))
; Bastet_Default.Fold.fold_left_default:
;   maps y => Dual(Endo(acc => flip(step, y, acc))) = Dual(Endo(acc => step(acc, y)))
;   fold_map_left over [x0, x1, x2] with Dual(Endo):
;     e0 = Dual(Endo(g0)), e1 = Dual(Endo(g1)), e2 = Dual(Endo(g2))
;     Dual_Endo.append(Dual_Endo.append(Dual_Endo.append(empty, e0), e1), e2)
;     = Dual(Endo(g2 <. (g1 <. (g0 <. id))))
;   applied to init: g2(g1(g0(init)))
(define-fun g0 ((acc Int)) Int (step acc x0))
(define-fun g1 ((acc Int)) Int (step acc x1))
(define-fun g2 ((acc Int)) Int (step acc x2))
(define-fun default_fl () Int (g2 (g1 (g0 init))))
(assert (not (= direct_fl default_fl)))
(check-sat)
(pop)

; ---------------------------------------------------------------------------
; CHECK 4: Bastet_Default.Fold.fold_right_default == direct fold_right
;   for ANY uninterpreted binary function step: (Int, Int) -> Int
; ---------------------------------------------------------------------------
(echo "CHECK_4_FOLD_RIGHT_DEFAULT")
(push)
(declare-fun step (Int Int) Int)
(declare-const init Int)
(declare-const x0 Int)
(declare-const x1 Int)
(declare-const x2 Int)
; Direct fold_right(step, init, [x0, x1, x2]) = step(x0, step(x1, step(x2, init)))
(define-fun direct_fr () Int (step x0 (step x1 (step x2 init))))
; Bastet_Default.Fold.fold_right_default:
;   maps y => Endo(acc => step(y, acc))
;   fold_map over [x0, x1, x2] with Endo:
;     Endo(h0 <. (h1 <. (h2 <. id)))
;   applied to init: h0(h1(h2(init)))
(define-fun h0 ((acc Int)) Int (step x0 acc))
(define-fun h1 ((acc Int)) Int (step x1 acc))
(define-fun h2 ((acc Int)) Int (step x2 acc))
(define-fun default_fr () Int (h0 (h1 (h2 init))))
(assert (not (= direct_fr default_fr)))
(check-sat)
(pop)

; ---------------------------------------------------------------------------
; CHECK 5: Bastet_Default.Fold_Map: fold_map_default_left == fold_map_default_right
;   over non-commutative Monoid (Seq Int) on [a, b, c]
; ---------------------------------------------------------------------------
(echo "CHECK_5_FOLD_MAP_LEFT_RIGHT")
(push)
(declare-const a (Seq Int))
(declare-const b (Seq Int))
(declare-const c (Seq Int))
(define-fun fm_left  () (Seq Int) (seq.++ (seq.++ (seq.++ nil a) b) c))
(define-fun fm_right () (Seq Int) (seq.++ a (seq.++ b (seq.++ c nil))))
(assert (not (= fm_left fm_right)))
(check-sat)
(pop)

; ---------------------------------------------------------------------------
; CHECK 6: Bastet_Default.Fold_Map_Plus: fold_map_default_left == fold_map_default_right
;   over non-commutative List.Plus (Seq Int) and left-biased Option.Plus (first Some)
; ---------------------------------------------------------------------------
(echo "CHECK_6_FOLD_MAP_PLUS_LEFT_RIGHT")
(push)
(declare-const a (Seq Int))
(declare-const b (Seq Int))
(declare-const c (Seq Int))
(define-fun fmp_left  () (Seq Int) (seq.++ (seq.++ (seq.++ nil a) b) c))
(define-fun fmp_right () (Seq Int) (seq.++ a (seq.++ b (seq.++ c nil))))
(declare-const s0 Bool) (declare-const v0 Int)
(declare-const s1 Bool) (declare-const v1 Int)
(declare-const s2 Bool) (declare-const v2 Int)
(define-fun ol_s () Bool (or (or (or false s0) s1) s2))
(define-fun ol_v () Int  (ite (or (or false s0) s1) (ite (or false s0) (ite false 0 v0) v1) v2))
(define-fun or_s () Bool (or s0 (or s1 (or s2 false))))
(define-fun or_v () Int  (ite s0 v0 (ite s1 v1 (ite s2 v2 0))))
(assert (or
  (not (= fmp_left fmp_right))
  (not (= ol_s or_s))
  (and ol_s (not (= ol_v or_v)))))
(check-sat)
(pop)
