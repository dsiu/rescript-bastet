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

describe("Float", () => {
  MochaI.run(TestFloat.suites)

  it("uses the smallest positive and largest finite float as bounds", () =>
    to_be(
      (Float.Constants.minValue, Float.Constants.maxValue),
      expect((Bastet_Float.Bounded.bottom, Bastet_Float.Bounded.top)),
      ...
    )
  )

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
