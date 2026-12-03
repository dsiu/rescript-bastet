module Stdlib_Array = Array
module Stdlib_Int = Int
module Stdlib_List = List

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

describe("List.Traversable", () => {
  module WithOption = List.Traversable(Option.Applicative)
  module WithList = List.Traversable(List.Applicative)
  module WithResult = List.Traversable(
    Result.Applicative({
      type t = string
    }),
  )
  module WithWriter = List.Traversable(Tuple.Applicative(String.Monoid))

  it("handles empty, singleton, and multi-element inputs across batch boundaries", () => {
    let double = x => Some(x * 2)
    let fail_on_four = x => x == 4 ? None : Some(x)
    to_be(
      (
        Some(list{}),
        Some(list{10}),
        Some(list{2, 4, 6, 8, 10, 12}),
        None,
      ),
      expect((
        WithOption.traverse(double, list{}),
        WithOption.traverse(double, list{5}),
        WithOption.traverse(double, list{1, 2, 3, 4, 5, 6}),
        WithOption.traverse(fail_on_four, list{1, 2, 3, 4, 5, 6}),
      )),
      ...
    )
  })

  it("preserves left-to-right effect order and right-to-left callback order", () => {
    let calls = []
    let step = x => {
      Stdlib_Array.push(calls, x)
      (Stdlib_Int.toString(x) ++ "-", x + 10)
    }
    let result = WithWriter.traverse(step, list{1, 2, 3, 4, 5, 6})
    let result_err = WithResult.traverse(
      x => x == 2 ? Error("e2") : x == 5 ? Error("e5") : Ok(x),
      list{1, 2, 3, 4, 5, 6},
    )
    to_be(
      (("1-2-3-4-5-6-", list{11, 12, 13, 14, 15, 16}), [6, 5, 4, 3, 2, 1], Error("e2")),
      expect((result, calls, result_err)),
      ...
    )
  })

  it("preserves branch order across batch boundaries", () => {
    let choices = x => x == 2 || x == 5 ? list{x, -x} : list{x}
    let actual = WithList.traverse(choices, list{1, 2, 3, 4, 5, 6})
    let expected = list{
      list{1, 2, 3, 4, 5, 6},
      list{1, 2, 3, 4, -5, 6},
      list{1, -2, 3, 4, 5, 6},
      list{1, -2, 3, 4, -5, 6},
    }
    to_be(expected, expect(actual), ...)
  })
})
