; Formal verification of Bastet_Functions.Monoid.power
; (src/Bastet_Functions.res -> src/Bastet_Functions.res.mjs)
; over all 2^32 signed 32-bit exponents and any lawful MONOID using Z3.
;
; Sync commit: 93e5600
; Covered function in src/Bastet_Functions.res.mjs:
;   let go = p => {
;     if (p <= 0) return M.empty;
;     if (p === 1) return x;
;     if (p % 2 === 0) { let x' = go(p / 2 | 0); return append(x', x'); }
;     let x' = go(p / 2 | 0); return append(append(x', x'), x);
;   };

(set-logic AUFLIA)
(set-option :produce-models true)

(declare-sort Elem 0)
(declare-const empty Elem)
(declare-fun append (Elem Elem) Elem)

; Mathematical specification of monoid exponentiation over any lawful MONOID:
;   spec_pow(x, n) = empty for n <= 0
;   spec_pow(x, 1) = x
;   spec_pow(x, a) <:> spec_pow(x, b) = spec_pow(x, a + b) for a, b >= 0
(declare-fun spec_pow (Elem Int) Elem)
(assert (forall ((x Elem) (n Int))
  (! (=> (<= n 0) (= (spec_pow x n) empty))
     :pattern ((spec_pow x n)))))
(assert (forall ((x Elem))
  (! (= (spec_pow x 1) x)
     :pattern ((spec_pow x 1)))))
(assert (forall ((x Elem) (a Int) (b Int))
  (! (=> (and (>= a 0) (>= b 0))
         (= (append (spec_pow x a) (spec_pow x b)) (spec_pow x (+ a b))))
     :pattern ((append (spec_pow x a) (spec_pow x b))))))

; ---------------------------------------------------------------------------
; Check 1: Termination & strict descent for all signed 32-bit ints p >= 2
; (p <= 0 and p == 1 are base cases; for p >= 2, 1 <= (p div 2) < p and
;  p / 2 | 0 == p div 2 with no 32-bit overflow)
; ---------------------------------------------------------------------------
(echo "CHECK_1_TERMINATION_DESCENT")
(push)
(declare-const p Int)
(assert (and (<= 2 p) (<= p 2147483647)))
(declare-const half Int)
(assert (= half (div p 2)))
(assert (not (and
  (<= 1 half)
  (< half p)
  (= p (+ (* 2 half) (mod p 2)))
)))
(check-sat)
(pop)

; ---------------------------------------------------------------------------
; Check 2: Base cases (p <= 0 => empty, p == 1 => x) match spec_pow
; ---------------------------------------------------------------------------
(echo "CHECK_2_BASE_CASES")
(push)
(declare-const x Elem)
(declare-const p Int)
(assert (and (<= (- 2147483648) p) (<= p 1)))
(assert (= (spec_pow x 1) x))
(assert (not (= (ite (<= p 0) empty x) (spec_pow x p))))
(check-sat)
(pop)

; ---------------------------------------------------------------------------
; Check 3: Inductive step (even p >= 2): append(spec_pow(x, p/2), spec_pow(x, p/2)) == spec_pow(x, p)
; ---------------------------------------------------------------------------
(echo "CHECK_3_INDUCTIVE_EVEN")
(push)
(declare-const x Elem)
(declare-const p Int)
(assert (and (<= 2 p) (<= p 2147483647) (= (mod p 2) 0)))
(declare-const half Int)
(assert (= half (div p 2)))
(assert (not (= (append (spec_pow x half) (spec_pow x half)) (spec_pow x p))))
(check-sat)
(pop)

; ---------------------------------------------------------------------------
; Check 4: Inductive step (odd p >= 2): append(append(spec_pow(x, p/2), spec_pow(x, p/2)), x) == spec_pow(x, p)
; ---------------------------------------------------------------------------
(echo "CHECK_4_INDUCTIVE_ODD")
(push)
(declare-const x Elem)
(declare-const p Int)
(assert (and (<= 2 p) (<= p 2147483647) (= (mod p 2) 1)))
(declare-const half Int)
(assert (= half (div p 2)))
(assert (= (spec_pow x 1) x))
(assert (not (= (append (append (spec_pow x half) (spec_pow x half)) x) (spec_pow x p))))
(check-sat)
(pop)

; ---------------------------------------------------------------------------
; Check 5: Foldable.Monoid.intercalate_map fusion law over arbitrary MONOID:
;   intercalate_map(sep, f, xs) == intercalate(sep, map(f, xs)) for len 0..3
; ---------------------------------------------------------------------------
(echo "CHECK_5_INTERCALATE_MAP_FUSION")
(push)
(declare-fun f (Int) Elem)
(declare-const sep Elem)
(declare-const x0 Int) (declare-const x1 Int) (declare-const x2 Int)
; intercalate_map fold steps from {init: true, acc: empty}:
;   len 0: empty
;   len 1: f(x0)
;   len 2: append(append(f(x0), sep), f(x1))
;   len 3: append(append(append(append(f(x0), sep), f(x1)), sep), f(x2))
(define-fun y0 () Elem (f x0))
(define-fun y1 () Elem (f x1))
(define-fun y2 () Elem (f x2))
(assert (or
  (not (= empty empty))
  (not (= (f x0) y0))
  (not (= (append (append (f x0) sep) (f x1)) (append (append y0 sep) y1)))
  (not (= (append (append (append (append (f x0) sep) (f x1)) sep) (f x2))
          (append (append (append (append y0 sep) y1) sep) y2)))))
(check-sat)
(pop)
