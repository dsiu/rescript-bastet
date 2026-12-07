open Bastet

open RescriptMocha.Mocha
open BsChai.Expect.Expect
open BsChai.Expect.Combos.End
open! Functors

describe("Functions helpers", () => {
  module Repeat = Functions.Monoid(Bastet.String.Monoid)
  module Array_Functor = Functions.Functor(Array.Functor)
  module Array_Apply = Functions.Apply(Array.Apply)
  module Reader_Apply = Functions.Apply'(
    Option.Apply,
    {
      type t = int
    },
  )
  module Option_Applicative = Functions.Applicative(Option.Applicative)
  module Option_Monad = Functions.Monad(Option.Monad)
  module Folds = Functions.Foldable(List.Foldable)
  module Surround = Folds.Semigroup(Bastet.String.Semigroup)
  module Join = Folds.Monoid(Bastet.String.Monoid)
  module Effects = Folds.Applicative(Option.Applicative)
  module First = Folds.Plus(Option.Plus)
  module Fold_Option = Folds.Monad(Option.Monad)

  it("repeats and guards values with the monoid identity", () =>
    to_be(
      (("", "", "ab", "abab", "ababab"), ("ab", "")),
      expect((
        (
          Repeat.power("ab", -1),
          Repeat.power("ab", 0),
          Repeat.power("ab", 1),
          Repeat.power("ab", 2),
          Repeat.power("ab", 3),
        ),
        (Repeat.guard(true, "ab"), Repeat.guard(false, "ab")),
      )),
      ...
    )
  )

  it("replaces payloads and applies each contained function", () =>
    to_be(
      ([(), ()], ["x", "x"], ["y", "y"], [7, 12], []),
      expect((
        Array_Functor.void([1, 2]),
        Array_Functor.void_right("x", [1, 2]),
        Array_Functor.void_left([1, 2], "y"),
        Array_Functor.flap([x => x + 1, x => x * 2], 6),
        Array_Functor.void([]),
      )),
      ...
    )
  )

  it("keeps all combinations when discarding either Apply payload", () =>
    to_be(
      ([1, 1, 2, 2], ["a", "b", "a", "b"], [(1, "a"), (1, "b"), (2, "a"), (2, "b")], [], []),
      expect((
        Array_Apply.apply_first([1, 2], ["a", "b"]),
        Array_Apply.apply_second([1, 2], ["a", "b"]),
        Array_Apply.apply_both([1, 2], ["a", "b"]),
        Array_Apply.apply_first([1, 2], []),
        Array_Apply.apply_second([], ["a", "b"]),
      )),
      ...
    )
  )

  it("lifts three to five arguments in order without dropping alternatives", () =>
    to_be(
      ([123, 143], ["abcd"], [(1, 2, 3, 4, 5), (1, 2, 3, 4, 6)], []),
      expect((
        Array_Apply.lift3((a, b, c) => 100 * a + 10 * b + c, [1], [2, 4], [3]),
        Array_Apply.lift4((a, b, c, d) => a ++ b ++ c ++ d, ["a"], ["b"], ["c"], ["d"]),
        Array_Apply.lift5((a, b, c, d, e) => (a, b, c, d, e), [1], [2], [3], [4], [5, 6]),
        Array_Apply.lift5((a, b, c, d, e) => (a, b, c, d, e), [1], [2], [], [4], [5]),
      )),
      ...
    )
  )

  it("shares the reader input across effects and preserves failure", () => {
    let f = x => x > 0 ? Some(x + 1) : None
    let g = x => Some(x * 2)
    to_be(
      (Some(3), Some(4), Some((3, 4)), None, Some(2), None),
      expect((
        Reader_Apply.apply_first(f, g, 2),
        Reader_Apply.apply_second(f, g, 2),
        Reader_Apply.apply_both(f, g, 2),
        Reader_Apply.apply_second(f, g, 0),
        Reader_Apply.apply_const(Option.Functor.map(x => x + 10, _), Some(2)),
        Reader_Apply.apply_const(_ => None, Some(2)),
      )),
      ...
    )
  })

  it("runs an applicative action only for the matching condition", () =>
    to_be(
      (Some(7), None, (None, Some()), (Some(), None)),
      expect((
        Option_Applicative.liftA1(x => x + 2, Some(5)),
        Option_Applicative.liftA1(x => x + 2, None),
        (Option_Applicative.when_(true, None), Option_Applicative.when_(false, None)),
        (Option_Applicative.unless(true, None), Option_Applicative.unless(false, None)),
      )),
      ...
    )
  )

  it("preserves Option failures through derived monad operations", () => {
    let f = x => x > 0 ? Some(x + 1) : None
    let g = x => Some(x * 2)
    to_be(
      (
        (Some(2), None, None),
        (Some(6), None),
        (Some("yes"), Some("no"), None),
        (Some(3), None),
        (Some(3), None, None),
        (None, Some(), None),
        (Some(), None, None),
      ),
      expect((
        (
          Option_Monad.flatten(Some(Some(2))),
          Option_Monad.flatten(Some(None)),
          Option_Monad.flatten(None),
        ),
        (
          Option_Monad.compose_kliesli_flipped(g, f, 2),
          Option_Monad.compose_kliesli_flipped(g, f, 0),
        ),
        (
          Option_Monad.if_m(Some(true), Some("yes"), Some("no")),
          Option_Monad.if_m(Some(false), Some("yes"), Some("no")),
          Option_Monad.if_m(None, Some("yes"), Some("no")),
        ),
        (Option_Monad.liftM1(x => x + 1, Some(2)), Option_Monad.liftM1(x => x + 1, None)),
        (
          Option_Monad.ap(Some(x => x + 1), Some(2)),
          Option_Monad.ap(None, Some(2)),
          Option_Monad.ap(Some(x => x + 1), None),
        ),
        (
          Option_Monad.when_(Some(true), None),
          Option_Monad.when_(Some(false), None),
          Option_Monad.when_(None, Some()),
        ),
        (
          Option_Monad.unless(Some(true), None),
          Option_Monad.unless(Some(false), None),
          Option_Monad.unless(None, Some()),
        ),
      )),
      ...
    )
  })

  it("places delimiters and separators around or between values in order", () => {
    let calls = []
    let render = n => {
      Stdlib.Array.push(calls, n)
      Int.Show.show(n)
    }
    to_be(
      ("|a|bc|", "#2#1#", "|", "abc", "", "a", "a|bc", "", "7", "2|1|3", [7, 2, 1, 3]),
      expect((
        Surround.surround(~delimiter="|", list{"a", "bc"}),
        Surround.surround_map(~delimiter="#", Int.Show.show, list{2, 1}),
        Surround.surround(~delimiter="|", list{}),
        Join.fold(list{"a", "bc"}),
        Join.intercalate(~separator="|", list{}),
        Join.intercalate(~separator="|", list{"a"}),
        Join.intercalate(~separator="|", list{"a", "bc"}),
        Join.intercalate_map(~separator="|", render, list{}),
        Join.intercalate_map(~separator="|", render, list{7}),
        Join.intercalate_map(~separator="|", render, list{2, 1, 3}),
        calls,
      )),
      ...
    )
  })

  it("sequences effects, chooses the first present value, and folds in input order", () => {
    let step = (acc, x) => x > 0 ? Some(acc * 10 + x) : None
    to_be(
      ((Some(), None, Some()), (Some(), None), (Some(2), None, None), (Some(123), None, Some(9))),
      expect((
        (
          Effects.traverse'(x => x > 0 ? Some(x) : None, list{1, 2}),
          Effects.traverse'(x => x > 0 ? Some(x) : None, list{1, 0, 2}),
          Effects.traverse'(_ => None, list{}),
        ),
        (Effects.sequence'(list{Some(1), Some(2)}), Effects.sequence'(list{Some(1), None})),
        (
          First.one_of(list{None, Some(2), Some(3)}),
          First.one_of(list{None}),
          First.one_of(list{}),
        ),
        (
          Fold_Option.fold_monad(step, 0, list{1, 2, 3}),
          Fold_Option.fold_monad(step, 0, list{1, 0, 3}),
          Fold_Option.fold_monad(step, 9, list{}),
        ),
      )),
      ...
    )
  })

  it("returns both the finished state and mapped values in original positions", () => {
    module T = Functions.Traversable(Array.Traversable)
    module M = T.Internal.Map_Accum({type t = int}, Array.Traversable)
    let step = (accum, value): T.Internal.accum<int, string> => {
      accum: accum * 10 + value,
      value: Int.Show.show(accum),
    }
    let left = M.map_accum_left(step, 9, [1, 2, 3])
    let right = M.map_accum_right(step, 9, [1, 2, 3])
    let empty = M.map_accum_right(step, 9, [])
    to_be(
      ((9123, ["9", "91", "912"]), (9321, ["932", "93", "9"]), (9, [])),
      expect(((left.accum, left.value), (right.accum, right.value), (empty.accum, empty.value))),
      ...
    )
  })

  it("preserves operand order in the derived infix operators", () => {
    module A = Functions.Infix.Apply(Array.Apply)
    module M = Functions.Infix.Monad(Option.Monad)
    module F = Functions.Infix.Void(Array.Functor)
    module E = Infix.Extend(Array.Extend)
    let first = n => n > 0 ? Some(n + 1) : None
    let second = n => Some(n * 2)
    let count = values => Stdlib.Array.length(values)
    to_be(
      ([1, 1, 2, 2], ["a", "b", "a", "b"], (Some(6), Some(6), None),
        (["x", "x"], ["y", "y"], [7, 12]), ([3, 2, 1], [])),
      expect((
        A.\"<*"([1, 2], ["a", "b"]),
        A.\"*>"([1, 2], ["a", "b"]),
        (M.\">=>"(first, second, 2), M.\"<=<"(second, first, 2), M.\"<=<"(second, first, 0)),
        (F.\"$>"([1, 2], "x"), F.\"<$"("y", [1, 2]), F.\"<@>"([x => x + 1, x => x * 2], 6)),
        (E.\"=>>"([1, 2, 3], count), E.\"=>>"([], count)),
      )),
      ...
    )
  })
})

describe("Functions", () =>
  describe("Traversable", () => {
    describe(
      "Array",
      () =>
        describe(
          "Scan",
          () => {
            let (scan_left, scan_right) = {
              open ArrayF.Int.Functions.Scan
              (scan_left, scan_right)
            }

            it("returns empty arrays for empty inputs", () =>
              to_be(([], []), expect((scan_left(\"+", 10, []), scan_right(\"+", 10, []))), ...)
            )

            describe(
              "scan_left",
              () =>
                it(
                  "should scan from the left",
                  () => {
                    to_be([1, 3, 6], expect(scan_left(\"+", 0, [1, 2, 3])))
                    to_be([9, 7, 4], expect(scan_left(\"-", 10, [1, 2, 3])))
                  },
                ),
            )
            describe(
              "scan_right",
              () =>
                it(
                  "should scan from the right (array)",
                  () => {
                    to_be([6, 5, 3], expect(scan_right(\"+", 0, [1, 2, 3])))
                    to_be([4, 5, 7], expect(scan_right(Function.flip(\"-", ...), 10, [1, 2, 3])))
                  },
                ),
            )
          },
        ),
    )
    describe(
      "List",
      () =>
        describe(
          "Scan",
          () => {
            let (scan_left, scan_right) = {
              open ListF.Int.Functions.Scan
              (scan_left, scan_right)
            }

            it("returns empty lists for empty inputs", () =>
              to_be(
                (list{}, list{}),
                expect((scan_left(\"+", 10, list{}), scan_right(\"+", 10, list{}))),
                ...
              )
            )

            describe(
              "scan_left",
              () =>
                it(
                  "should scan from the left",
                  () => {
                    to_be(list{1, 3, 6}, expect(scan_left(\"+", 0, list{1, 2, 3})))
                    to_be(list{9, 7, 4}, expect(scan_left(\"-", 10, list{1, 2, 3})))
                  },
                ),
            )
            describe(
              "scan_right",
              () =>
                it(
                  "should scan from the right (array)",
                  () => {
                    to_be(list{6, 5, 3}, expect(scan_right(\"+", 0, list{1, 2, 3})))
                    to_be(
                      list{4, 5, 7},
                      expect(scan_right(Function.flip(\"-", ...), 10, list{1, 2, 3})),
                    )
                  },
                ),
            )
          },
        ),
    )
  })
)
