module Stdlib_Int = Int

open! Bastet

open RescriptMocha.Mocha
open BsJsverify.Verify.Arbitrary
open BsChai.Expect.Expect
open BsChai.Expect.Combos.End

module ArbitraryInt: Test.ARBITRARY with type t = int and type arbitrary<'a> = arbitrary<'a> = {
  type t = int

  type arbitrary<'a> = arbitrary<'a>

  // The fourth root keeps products of up to four generated values in range.
  let bound = Int.Bounded.top->Stdlib_Int.toFloat->Math.sqrt->Math.sqrt->Stdlib_Int.fromFloat

  // Multiplication is cancellative only for nonzero factors.
  let make = smap(
    value => value < 0 ? value : value + 1,
    value => value < 0 ? value : value - 1,
    ~newShow=Stdlib_Int.toString(_),
    arb_int(-bound, bound - 1),
  )
}

module TestInt = Test.Int(MochaI.Test, JsVerifyI.Quickcheck, ArbitraryInt)
module VerifyEuclideanRing = Verify.Compare.Euclidean_Ring(Int.Euclidean_Ring, Int.Eq)

describe("Int", () => {
  MochaI.run(TestInt.suites)

  it("uses the full ReScript int bounds", () =>
    to_be(
      (Stdlib_Int.Constants.minValue, Stdlib_Int.Constants.maxValue),
      expect((Int.Bounded.bottom, Int.Bounded.top)),
      ...
    )
  )

  it("clamps Euclidean_Ring.degree at min_int so degree is always non-negative", () => {
    let minInt = Int.Bounded.bottom
    let maxInt = Int.Bounded.top
    to_be(
      (maxInt, maxInt, 0, maxInt, true),
      expect((
        Int.Euclidean_Ring.degree(minInt),
        Int.Euclidean_Ring.degree(-maxInt),
        Int.Euclidean_Ring.degree(0),
        Int.Euclidean_Ring.degree(maxInt),
        VerifyEuclideanRing.non_negative_degree(minInt),
      )),
      ...
    )
  })

  it("satisfies Euclidean_Ring.remainder at min_int except the 32-bit saturation ceiling", () => {
    let minInt = Int.Bounded.bottom
    let maxInt = Int.Bounded.top
    to_be(
      (true, true, true, false, false),
      expect((
        VerifyEuclideanRing.remainder(-1, minInt),
        VerifyEuclideanRing.remainder(minInt, minInt),
        VerifyEuclideanRing.remainder(maxInt - 1, minInt),
        VerifyEuclideanRing.remainder(maxInt, minInt),
        VerifyEuclideanRing.remainder(-maxInt, minInt),
      )),
      ...
    )
  })
})
