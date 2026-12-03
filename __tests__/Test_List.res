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

describe("List.Show", () => {
  module IntShow = List.Show(Bastet.Int.Show)
  module StringShow = List.Show(Bastet.String.Show)

  it("formats empty, singleton, multi-element, and empty-string lists", () => {
    to_be(
      ("[]", "[1]", "[1, 2, 3]", "[]", "[, ]", "[, a]"),
      expect((
        IntShow.show(list{}),
        IntShow.show(list{1}),
        IntShow.show(list{1, 2, 3}),
        StringShow.show(list{""}),
        StringShow.show(list{"", ""}),
        StringShow.show(list{"", "a"}),
      )),
      ...
    )
  })

  it("calls the element Show once per element in left-to-right order", () => {
    let calls = []
    module RecordingShow = List.Show({
      type t = int
      let show = n => {
        Stdlib_Array.push(calls, n)
        Bastet.Int.Show.show(n)
      }
    })
    let result = RecordingShow.show(list{10, 20, 30})
    to_be(("[10, 20, 30]", [10, 20, 30]), expect((result, calls)), ...)
  })

  it("formats long lists without overflowing the call stack", () => {
    let count = 20000
    let xs = Stdlib_List.make(~length=count, 1)
    let result = IntShow.show(xs)
    let expected = "[" ++ Stdlib_Array.join(Stdlib_Array.make(~length=count, "1"), ", ") ++ "]"
    to_be(expected, expect(result), ...)
  })
})
