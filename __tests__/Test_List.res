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

describe("List.Unfoldable", () => {
  it("handles empty, singleton, and ordered unfolds while invoking the step in seed order", () => {
    let empty = List.Unfoldable.unfold(_ => None, 0)
    let singleton = List.Unfoldable.unfold(n =>
      switch n {
      | 0 => Some(42, 1)
      | _ => None
      }
    , 0)
    let seen = []
    let ordered = List.Unfoldable.unfold(n => {
      Stdlib_Array.push(seen, n)
      switch n > 0 {
      | true => Some(n * 10, n - 1)
      | false => None
      }
    }, 3)
    to_be(
      (list{}, list{42}, list{30, 20, 10}, [3, 2, 1, 0]),
      expect((empty, singleton, ordered, seen)),
      ...
    )
  })

  it("unfolds large sequences without overflowing the call stack", () => {
    let count = 50000
    let result = List.Unfoldable.unfold(n =>
      switch n < count {
      | true => Some(n, n + 1)
      | false => None
      }
    , 0)
    let as_array = Stdlib_List.toArray(result)
    to_be(
      (count, Some(0), Some(25000), Some(count - 1)),
      expect((
        Stdlib_Array.length(as_array),
        Stdlib_Array.get(as_array, 0),
        Stdlib_Array.get(as_array, 25000),
        Stdlib_Array.get(as_array, count - 1),
      )),
      ...
    )
  })
})

describe("List.Foldable.fold_right", () => {
  it("folds right-to-left in non-commutative order and stays stack-safe on large lists", () => {
    let ordered = List.Foldable.fold_right((x, acc) => "(" ++ Stdlib_Int.toString(x) ++ "," ++ acc ++ ")", "0", list{1, 2, 3})
    let empty = List.Foldable.fold_right((x, acc) => x + acc, 7, list{})
    let count = 50000
    let large = Stdlib_List.fromArray(Stdlib_Array.fromInitializer(~length=count, _ => 1))
    let large_sum = List.Foldable.fold_right((x, acc) => x + acc, 0, large)
    to_be(("(1,(2,(3,0)))", 7, count), expect((ordered, empty, large_sum)), ...)
  })
})

describe("List.Foldable.Fold_Map_Plus", () => {
  module WithList = Functors.ListF.List.Fold_Map_Plus
  module WithOption = Functors.ListF.Option.Fold_Map_Plus
  module WithDict = List.Foldable.Fold_Map_Plus(Bastet.Dict.Plus)

  it("returns empty without invoking the callback on empty input", () => {
    let calls = ref(0)
    let list_result = WithList.fold_map(x => {
      calls := calls.contents + 1
      list{x}
    }, list{})
    let option_result = WithOption.fold_map(x => {
      calls := calls.contents + 1
      Some(x)
    }, list{})
    to_be((list{}, None, 0), expect((list_result, option_result, calls.contents)), ...)
  })

  it("preserves element order across multi-element chunks and large lists", () => {
    let expand = x =>
      switch x {
      | 0 => list{}
      | n => list{n, n * 10, n * 100}
      }
    let result = WithList.fold_map(expand, list{1, 0, 2, 0, 3})
    let large_expected = Stdlib_Array.fromInitializer(~length=5000, i => i)
    let large_input = Stdlib_List.fromArray(large_expected)
    let large_result = WithList.fold_map(x => list{x}, large_input)->Stdlib_List.toArray
    to_be(
      (list{1, 10, 100, 2, 20, 200, 3, 30, 300}, large_expected),
      expect((result, large_result)),
      ...
    )
  })

  it("preserves left-bias for Option.Plus and Dict.Plus", () => {
    let first_even = WithOption.fold_map(x => mod(x, 2) == 0 ? Some(x) : None, list{1, 4, 6, 8})
    let no_even = WithOption.fold_map(x => mod(x, 2) == 0 ? Some(x) : None, list{1, 3, 5})
    let dict_result = WithDict.fold_map(
      x => Stdlib_Dict.fromArray([("shared", x), (Stdlib_Int.toString(x), x * 10)]),
      list{1, 2, 3},
    )
    to_be(
      (Some(4), None, Some(1), Some(10), Some(20), Some(30)),
      expect((
        first_even,
        no_even,
        Stdlib_Dict.get(dict_result, "shared"),
        Stdlib_Dict.get(dict_result, "1"),
        Stdlib_Dict.get(dict_result, "2"),
        Stdlib_Dict.get(dict_result, "3"),
      )),
      ...
    )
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
    let large_count = 20000
    let large_input = Stdlib_List.fromArray(Stdlib_Array.fromInitializer(~length=large_count, i => i))
    let large_len = switch WithOption.traverse(x => Some(x + 1), large_input) {
    | Some(ys) => Stdlib_List.length(ys)
    | None => -1
    }
    to_be(
      (
        Some(list{}),
        Some(list{10}),
        Some(list{2, 4, 6, 8, 10}),
        Some(list{2, 4, 6, 8, 10, 12}),
        None,
        large_count,
      ),
      expect((
        WithOption.traverse(double, list{}),
        WithOption.traverse(double, list{5}),
        WithOption.traverse(double, list{1, 2, 3, 4, 5}),
        WithOption.traverse(double, list{1, 2, 3, 4, 5, 6}),
        WithOption.traverse(fail_on_four, list{1, 2, 3, 4, 5, 6}),
        large_len,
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
