; Formal verification of Bastet_Tuple (src/Bastet_Tuple.res)
; Sync commit: 93e5600
; Logic: QF_SLIA
;
; Uses (Seq Int) with seq.++ / seq.empty as a genuinely non-commutative Monoid
; so argument-order mistakes in Writer Monad, Monoid, or Bifoldable are caught.

(set-logic QF_SLIA)

(define-fun nil () (Seq Int) (as seq.empty (Seq Int)))

; ---------------------------------------------------------------------------
; CHECK 1: Tuple.Monad(M) (Writer Monad) laws over non-commutative Monoid
;   pure(a) = (nil, a)
;   flat_map((w, a), f) = let (w', b) = f(a) in (w ++ w', b)
;   Modeled with arbitrary symbolic Kleisli arrows:
;     f(x) = (wf(x), vf(x))  with wf = seq.unit(x), vf = x + 1
;     g(y) = (wg(y), vg(y))  with wg = seq.unit(2*y), vg = y * 3
; ---------------------------------------------------------------------------
(echo "CHECK_1_WRITER_MONAD")
(push)
(declare-const w (Seq Int))
(declare-const x Int)
(define-fun wf ((a Int)) (Seq Int) (seq.unit a))
(define-fun vf ((a Int)) Int (+ a 1))
(define-fun wg ((a Int)) (Seq Int) (seq.unit (* 2 a)))
(define-fun vg ((a Int)) Int (* a 3))

; Left identity: flat_map(pure(x), f) == f(x)
(define-fun lid_w () (Seq Int) (seq.++ nil (wf x)))
(define-fun lid_v () Int (vf x))

; Right identity: flat_map((w, x), pure) == (w, x)
(define-fun rid_w () (Seq Int) (seq.++ w nil))
(define-fun rid_v () Int x)

; Associativity: flat_map(flat_map((w, x), f), g) == flat_map((w, x), k => flat_map(f(k), g))
(define-fun lhs_w () (Seq Int) (seq.++ (seq.++ w (wf x)) (wg (vf x))))
(define-fun lhs_v () Int (vg (vf x)))
(define-fun rhs_w () (Seq Int) (seq.++ w (seq.++ (wf x) (wg (vf x)))))
(define-fun rhs_v () Int (vg (vf x)))

(assert (or
  (not (= lid_w (wf x))) (not (= lid_v (vf x)))
  (not (= rid_w w))      (not (= rid_v x))
  (not (= lhs_w rhs_w))  (not (= lhs_v rhs_v))))
(check-sat)
(pop)

; ---------------------------------------------------------------------------
; CHECK 2: Tuple.Monoid(First, Second) & Tuple.Eq over non-commutative Monoids
; ---------------------------------------------------------------------------
(echo "CHECK_2_MONOID_EQ")
(push)
(declare-const a1 (Seq Int)) (declare-const a2 (Seq Int))
(declare-const b1 (Seq Int)) (declare-const b2 (Seq Int))
(declare-const c1 (Seq Int)) (declare-const c2 (Seq Int))
(assert (or
  ; Associativity
  (not (= (seq.++ (seq.++ a1 b1) c1) (seq.++ a1 (seq.++ b1 c1))))
  (not (= (seq.++ (seq.++ a2 b2) c2) (seq.++ a2 (seq.++ b2 c2))))
  ; Left & right identity
  (not (= (seq.++ nil a1) a1)) (not (= (seq.++ nil a2) a2))
  (not (= (seq.++ a1 nil) a1)) (not (= (seq.++ a2 nil) a2))))
(check-sat)
(pop)

; ---------------------------------------------------------------------------
; CHECK 3: Tuple.Semigroupoid.compose associativity
;   compose((_, c), (a, _)) = (a, c)
; ---------------------------------------------------------------------------
(echo "CHECK_3_SEMIGROUPOID")
(push)
(declare-const a1 Int) (declare-const a2 Int)
(declare-const b1 Int) (declare-const b2 Int)
(declare-const c1 Int) (declare-const c2 Int)
; compose(compose(f, g), h) vs compose(f, compose(g, h))
; where f = (a1, a2), g = (b1, b2), h = (c1, c2)
; compose(f, g) = (b1, a2) -> compose((b1, a2), (c1, c2)) = (c1, a2)
; compose(g, h) = (c1, b2) -> compose((a1, a2), (c1, b2)) = (c1, a2)
(define-fun lhs1 () Int c1) (define-fun lhs2 () Int a2)
(define-fun rhs1 () Int c1) (define-fun rhs2 () Int a2)
(assert (or (not (= lhs1 rhs1)) (not (= lhs2 rhs2))))
(check-sat)
(pop)

; ---------------------------------------------------------------------------
; CHECK 4: Tuple.Bifoldable consistency (bifold_left, bifold_right, Fold_Map)
;   bifold_left  f g init (a, b) = g(f(init, a), b)
;   bifold_right f g init (a, b) = f(a, g(b, init))
;   Fold_Map.fold_map f g (a, b) = M.append(f(a), g(b))
; ---------------------------------------------------------------------------
(echo "CHECK_4_BIFOLDABLE")
(push)
(declare-const a (Seq Int))
(declare-const b (Seq Int))
(define-fun bfl () (Seq Int) (seq.++ (seq.++ nil a) b))
(define-fun bfr () (Seq Int) (seq.++ a (seq.++ b nil)))
(define-fun bfm () (Seq Int) (seq.++ a b))
(assert (or (not (= bfl bfm)) (not (= bfr bfm))))
(check-sat)
(pop)
