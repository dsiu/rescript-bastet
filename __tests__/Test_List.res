module Stdlib_Array = Array

open! Bastet

open RescriptMocha.Mocha
open BsChai.Expect.Expect
open BsChai.Expect.Combos.End
open BsJsverify.Verify.Arbitrary

module ArbitraryList: Test.ARBITRARY_A
  with type t<'a> = list<'a>
  and type arbitrary<'a> = arbitrary<'a> = {
  type t<'a> = list<'a>

  type arbitrary<'a> = arbitrary<'a>

  let make = arb_list

  let make_bound = arb_list
}

module ArbitraryListInt: Test.ARBITRARY
  with type t = list<int>
  and type arbitrary<'a> = arbitrary<'a> = {
  type t = list<int>

  type arbitrary<'a> = arbitrary<'a>

  let make = arb_list(arb_int(-1000, 1000))
}

module TestList = Test.List(MochaI.Test, JsVerifyI.Quickcheck, ArbitraryListInt, ArbitraryList)
module Suites = Test.Make(MochaI.Test, JsVerifyI.Quickcheck)
module Alternative = Suites.Alternative(Bastet.List.Alternative, ArbitraryList)

describe("List'", () => MochaI.run(list{Alternative.suite("List"), ...TestList.suites}))

describe("List.Eq", () => {
  it("rejects unequal lengths without comparing elements", () => {
    let calls = ref(0)
    module Eq = List.Eq({
      type t = int
      let eq = (a, b) => {
        calls := calls.contents + 1
        a == b
      }
    })
    let result = Eq.eq(list{1, 2}, list{1})
    to_be((false, 0), expect((result, calls.contents)), ...)
  })

  it("uses the supplied equality in order and stops at the first mismatch", () => {
    let compared = []
    module Eq = List.Eq({
      type t = int
      let eq = (a, b) => {
        Stdlib_Array.push(compared, (a, b))
        a - b == 10
      }
    })
    let result = Eq.eq(list{11, 12, 13}, list{1, 3, 3})
    to_be((false, [(11, 1), (12, 3)]), expect((result, compared)), ...)
  })
})
