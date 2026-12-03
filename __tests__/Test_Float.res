open RescriptMocha.Mocha
open BsChai.Expect.Expect
open BsChai.Expect.Combos.End
open BsJsverify.Verify.Arbitrary

module ArbitraryFloat: Bastet_Test.ARBITRARY
  with type t = float
  and type arbitrary<'a> = arbitrary<'a> = {
  type t = float

  type arbitrary<'a> = arbitrary<'a>

  let upper = Math.pow(Bastet_Float.Bounded.top, ~exp=1.0 /. 150.0)
  let scale = 65536.0

  // Positive multiples of 2^-16 keep subtraction exact and reciprocals finite.
  let make = smap(
    index => Int.toFloat(index) /. scale,
    value => Int.fromFloat(value *. scale),
    ~newShow=Float.toString(_),
    arb_int(1, Int.fromFloat(upper *. scale)),
  )
}

module ApproximatelyEq = {
  type t = float

  let eq = (a, b) => {
    let scale = Math.max(Math.abs(a), Math.abs(b))
    Float.isFinite(scale) &&
    Bastet_Float.approximately_equal(~tolerance=8.0 *. Float.Constants.epsilon *. scale, a, b)
  }
}

module TestFloat = Bastet_Test.Float(
  ApproximatelyEq,
  MochaI.Test,
  JsVerifyI.Quickcheck,
  ArbitraryFloat,
)

module ExactDivision = Bastet_Test.Make(MochaI.Test, JsVerifyI.Quickcheck)
module PowerOfTwo = {
  let make = smap(
    exponent => Math.pow(2.0, ~exp=Int.toFloat(exponent)),
    value => Int.fromFloat(Math.log2(value)),
    ~newShow=Float.toString(_),
    arb_int(-20, 20),
  )
}
module ExactDivisionRing = ExactDivision.Division_Ring(Bastet_Float.Division_Ring, PowerOfTwo)
module ExactField = ExactDivision.Field(Bastet_Float.Field, PowerOfTwo)

describe("Float", () => {
  MochaI.run(TestFloat.suites)
  MochaI.run(list{ExactDivisionRing.suite("Exact float"), ExactField.suite("Exact float")})

  it("uses the smallest and largest finite floats as bounds", () => {
    module V = Bastet.Verify.Bounded(Bastet_Float.Bounded)
    to_be(
      (
        (-.Float.Constants.maxValue, Float.Constants.maxValue),
        (true, true, true, true, true, true),
        (false, false, false),
      ),
      expect((
        (Bastet_Float.Bounded.bottom, Bastet_Float.Bounded.top),
        (
          V.bounded(-.Float.Constants.maxValue),
          V.bounded(-1.0),
          V.bounded(-0.0),
          V.bounded(0.0),
          V.bounded(Float.Constants.minValue),
          V.bounded(Float.Constants.maxValue),
        ),
        (
          V.bounded(Float.Constants.negativeInfinity),
          V.bounded(Float.Constants.positiveInfinity),
          V.bounded(Float.Constants.nan),
        ),
      )),
      ...
    )
  })

  it("orders NaN least (matching Float.compare) and treats NaN as equal to itself in Eq and Ord", () => {
    module VerifyEq = Bastet.Verify.Eq(Bastet_Float.Eq)
    module VerifyOrd = Bastet.Verify.Ord(Bastet_Float.Ord)
    let neg_inf = Float.Constants.negativeInfinity
    let pos_inf = Float.Constants.positiveInfinity
    let nan = Float.Constants.nan
    to_be(
      (
        (#less_than, #greater_than, #equal_to, #equal_to),
        (true, false, true, true),
        (true, true, true, true),
      ),
      expect((
        (
          Bastet_Float.Ord.compare(nan, neg_inf),
          Bastet_Float.Ord.compare(neg_inf, nan),
          Bastet_Float.Ord.compare(nan, nan),
          Bastet_Float.Ord.compare(-0.0, 0.0),
        ),
        (
          Bastet_Float.Eq.eq(nan, nan),
          Bastet_Float.Eq.eq(neg_inf, nan),
          Bastet_Float.Ord.eq(nan, nan),
          Bastet_Float.Eq.eq(-0.0, 0.0),
        ),
        (
          VerifyEq.reflexivity(nan),
          VerifyOrd.reflexivity(nan),
          VerifyOrd.antisymmetry(nan, neg_inf),
          VerifyOrd.transitivity(nan, neg_inf, pos_inf),
        ),
      )),
      ...
    )
  })

  it("handles infinities, NaN, and negative tolerance in approximately_equal", () => {
    let neg_inf = Float.Constants.negativeInfinity
    let pos_inf = Float.Constants.positiveInfinity
    let nan = Float.Constants.nan
    to_be(
      (true, true, false, false, false, false, false),
      expect((
        Bastet_Float.approximately_equal(~tolerance=0.0, pos_inf, pos_inf),
        Bastet_Float.approximately_equal(~tolerance=0.0, neg_inf, neg_inf),
        Bastet_Float.approximately_equal(~tolerance=0.0, pos_inf, neg_inf),
        Bastet_Float.approximately_equal(~tolerance=1.0, pos_inf, Float.Constants.maxValue),
        Bastet_Float.approximately_equal(~tolerance=0.0, nan, nan),
        Bastet_Float.approximately_equal(~tolerance=-1.0, 1.0, 1.0),
        Bastet_Float.approximately_equal(~tolerance=nan, 1.0, 1.0),
      )),
      ...
    )
  })

  it("checks division cancellation when distinct quotients round to the same four digits", () => {
    module V = Bastet.Verify.Compare.Quasigroup(Bastet.Float.Divisive.Quasigroup, ApproximatelyEq)
    let a = 111.47255920608163
    let b = 95.25300888991893
    let c = 95.31170915723541
    let left = a /. b
    let right = a /. c
    let round = Float.toPrecision(_, ~digits=4)
    to_be((true, true, true), expect((
      left != right,
      round(left) == round(right),
      V.cancellative(a, b, c),
    )), ...)
  })
})
