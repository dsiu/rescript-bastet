module Stdlib_Int = Int

open! Bastet

open RescriptMocha.Mocha
open BsJsverify.Verify.Arbitrary

module ArbitraryInt: Test.ARBITRARY with type t = int and type arbitrary<'a> = arbitrary<'a> = {
  type t = int

  type arbitrary<'a> = arbitrary<'a>

  // The fourth root keeps products of up to four generated values in range.
  let bound = Int.Bounded.top->Stdlib_Int.toFloat->Math.sqrt->Math.sqrt->Stdlib_Int.fromFloat

  // The Euclidean degree law exercised by this suite assumes nonzero factors.
  let make = smap(
    value => value < 0 ? value : value + 1,
    value => value < 0 ? value : value - 1,
    ~newShow=Stdlib_Int.toString(_),
    arb_int(-bound, bound - 1),
  )
}

module TestInt = Test.Int(MochaI.Test, JsVerifyI.Quickcheck, ArbitraryInt)

describe("Int", () => MochaI.run(TestInt.suites))
