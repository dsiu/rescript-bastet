; Formal verification of Bastet_Date (src/Bastet_Date.res)
; Sync commit: 505c817
; Logic: QF_LIA
;
; Exact ECMA-262 Date model:
;   MAX_TIME = 8640000000000000 (8.64e15 ms, exact in IEEE-754 float64).
;   A Date is (nan: Bool, ms: Int) with:
;     nan => ms = 0
;     not nan => -MAX_TIME <= ms <= MAX_TIME
;   new Date(a.getTime() + b.getTime()) produces Invalid Date (nan=true)
;   iff a or b is Invalid Date or |ma + mb| > MAX_TIME.

(set-logic QF_LIA)

(define-fun MAX_TIME () Int 8640000000000000)

(define-fun valid_date ((n Bool) (m Int)) Bool
  (ite n (= m 0) (and (<= (- MAX_TIME) m) (<= m MAX_TIME))))

(define-fun date_cmp ((na Bool) (ma Int) (nb Bool) (mb Int)) Int
  (ite na
    (ite nb 0 1)
    (ite nb -1
      (ite (< ma mb) -1 (ite (> ma mb) 1 0)))))

(define-fun date_eq ((na Bool) (ma Int) (nb Bool) (mb Int)) Bool
  (= (date_cmp na ma nb mb) 0))

(define-fun date_add_nan ((na Bool) (ma Int) (nb Bool) (mb Int)) Bool
  (or na nb (> (+ ma mb) MAX_TIME) (< (+ ma mb) (- MAX_TIME))))

(define-fun date_add_ms ((na Bool) (ma Int) (nb Bool) (mb Int)) Int
  (ite (date_add_nan na ma nb mb) 0 (+ ma mb)))

; ---------------------------------------------------------------------------
; CHECK 1: Date.Ord & Date.Eq total order laws (including Invalid Date / NaN)
; ---------------------------------------------------------------------------
(echo "CHECK_1_ORD_EQ")
(push)
(declare-const na Bool) (declare-const ma Int)
(declare-const nb Bool) (declare-const mb Int)
(declare-const nc Bool) (declare-const mc Int)
(assert (valid_date na ma))
(assert (valid_date nb mb))
(assert (valid_date nc mc))
(assert (or
  (not (= (date_cmp na ma na ma) 0))
  (not (= (date_eq na ma nb mb) (= (date_cmp na ma nb mb) 0)))
  (not (= (date_cmp na ma nb mb) (- (date_cmp nb mb na ma))))
  (and (<= (date_cmp na ma nb mb) 0)
       (<= (date_cmp nb mb nc mc) 0)
       (> (date_cmp na ma nc mc) 0))))
(check-sat)
(pop)

; ---------------------------------------------------------------------------
; CHECK 2: Date.Monoid identity (empty = Date.fromTime(0.0))
; ---------------------------------------------------------------------------
(echo "CHECK_2_MONOID_IDENTITY")
(push)
(declare-const na Bool) (declare-const ma Int)
(assert (valid_date na ma))
(assert (or
  (not (date_eq (date_add_nan false 0 na ma) (date_add_ms false 0 na ma) na ma))
  (not (date_eq (date_add_nan na ma false 0) (date_add_ms na ma false 0) na ma))))
(check-sat)
(pop)

; ---------------------------------------------------------------------------
; CHECK 3: Date.Semigroup associativity on documented representable-sum domain
;   (README.md: holds whenever every intermediate & final sum in both groupings
;   stays within [-8.64e15, +8.64e15] ms, or any input is Invalid Date).
; ---------------------------------------------------------------------------
(define-fun in_range ((x Int)) Bool
  (and (<= (- MAX_TIME) x) (<= x MAX_TIME)))

(echo "CHECK_3_SEMIGROUP_ASSOC")
(push)
(declare-const na Bool) (declare-const ma Int)
(declare-const nb Bool) (declare-const mb Int)
(declare-const nc Bool) (declare-const mc Int)
(assert (valid_date na ma))
(assert (valid_date nb mb))
(assert (valid_date nc mc))
(assert (or na nb nc
  (and (in_range (+ ma mb))
       (in_range (+ mb mc))
       (in_range (+ (+ ma mb) mc)))))
(assert (not (date_eq
  (date_add_nan (date_add_nan na ma nb mb) (date_add_ms na ma nb mb) nc mc)
  (date_add_ms  (date_add_nan na ma nb mb) (date_add_ms na ma nb mb) nc mc)
  (date_add_nan na ma (date_add_nan nb mb nc mc) (date_add_ms nb mb nc mc))
  (date_add_ms  na ma (date_add_nan nb mb nc mc) (date_add_ms nb mb nc mc)))))
(check-sat)
(pop)

; ---------------------------------------------------------------------------
; CHECK 4: Date.Medial_Magma bicommutativity on documented representable-sum domain
;   (README.md: holds whenever every intermediate & final sum in both groupings
;   stays within [-8.64e15, +8.64e15] ms, or any input is Invalid Date).
; ---------------------------------------------------------------------------
(echo "CHECK_4_MEDIAL_MAGMA")
(push)
(declare-const na Bool) (declare-const ma Int)
(declare-const nb Bool) (declare-const mb Int)
(declare-const nc Bool) (declare-const mc Int)
(declare-const nd Bool) (declare-const md Int)
(assert (valid_date na ma))
(assert (valid_date nb mb))
(assert (valid_date nc mc))
(assert (valid_date nd md))
(assert (or na nb nc nd
  (and (in_range (+ ma mb))
       (in_range (+ mc md))
       (in_range (+ ma mc))
       (in_range (+ mb md))
       (in_range (+ (+ ma mb) (+ mc md))))))
(assert (not (date_eq
  (date_add_nan (date_add_nan na ma nb mb) (date_add_ms na ma nb mb)
                (date_add_nan nc mc nd md) (date_add_ms nc mc nd md))
  (date_add_ms  (date_add_nan na ma nb mb) (date_add_ms na ma nb mb)
                (date_add_nan nc mc nd md) (date_add_ms nc mc nd md))
  (date_add_nan (date_add_nan na ma nc mc) (date_add_ms na ma nc mc)
                (date_add_nan nb mb nd md) (date_add_ms nb mb nd md))
  (date_add_ms  (date_add_nan na ma nc mc) (date_add_ms na ma nc mc)
                (date_add_nan nb mb nd md) (date_add_ms nb mb nd md)))))
(check-sat)
(pop)
