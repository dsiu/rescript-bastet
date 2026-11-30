open! Bastet

open RescriptMocha.Mocha
open BsChai.Expect.Expect
open BsChai.Expect.Combos.End

module TestDefault = Test.Default(MochaI.Test, JsVerifyI.Quickcheck)

describe("Default", () => {
  MochaI.run(TestDefault.suites)

  it("derives directional folds with the initial value on the correct side", () => {
    module F = Default.Fold(List.Foldable)
    to_be(
      ("i>a>b", "a>b>i", "i", "i"),
      expect((
        F.fold_left_default((a, x) => a ++ ">" ++ x, "i", list{"a", "b"}),
        F.fold_right_default((x, a) => x ++ ">" ++ a, "i", list{"a", "b"}),
        F.fold_left_default((a, x) => a ++ ">" ++ x, "i", list{}),
        F.fold_right_default((x, a) => x ++ ">" ++ a, "i", list{}),
      )),
      ...
    )
  })

  it("fold-maps in input order regardless of fold direction", () => {
    module F = Default.Fold_Map(String.Monoid, List.Foldable)
    module A = Default.Fold_Map_Any(
      {
        type t<'a> = list<'a>
        let append = List.Alt.alt
        let empty = list{}
      },
      List.Foldable,
    )
    module P = Default.Fold_Map_Plus(Option.Plus, List.Foldable)
    let first_positive = x => x > 0 ? Some(x) : None
    to_be(
      ("21", "21", "", list{2, 1}, list{2, 1}, list{}, Some(2), Some(2), None),
      expect((
        F.fold_map_default_left(Int.Show.show, list{2, 1}),
        F.fold_map_default_right(Int.Show.show, list{2, 1}),
        F.fold_map_default_right(Int.Show.show, list{}),
        A.fold_map_default_left(x => list{x}, list{2, 1}),
        A.fold_map_default_right(x => list{x}, list{2, 1}),
        A.fold_map_default_right(x => list{x}, list{}),
        P.fold_map_default_left(first_positive, list{0, 2, 1}),
        P.fold_map_default_right(first_positive, list{0, 2, 1}),
        P.fold_map_default_right(first_positive, list{}),
      )),
      ...
    )
  })

  it("polymorphic fold maps preserve source order and the empty identity", () => {
    module M = {
      type t<'a> = list<'a>
      let append = List.Alt.alt
      let empty = list{}
    }
    module A = Array.Foldable.Fold_Map_Any(M)
    module D = Dict.Foldable.Fold_Map_Any(M)
    module O = Option.Foldable.Fold_Map_Any(M)
    module T = Tuple.Foldable({type t = string})
    module F = T.Fold_Map_Any(M)
    module U = Dual.Foldable.Fold_Map_Any(M)
    let expand = x => list{x, -x}
    to_be(
      ((list{2, -2, 1, -1}, list{}), (list{2, -2, 1, -1}, list{}),
        (list{2, -2}, list{}), list{2, -2}, list{2, -2}),
      expect((
        (A.fold_map(expand, [2, 1]), A.fold_map(expand, [])),
        (D.fold_map(expand, Dict.unsafe_from_object({"b": 2, "a": 1})),
          D.fold_map(expand, Stdlib.Dict.make())),
        (O.fold_map(expand, Some(2)), O.fold_map(expand, None)),
        F.fold_map(expand, ("ignored", 2)),
        U.fold_map(expand, Dual.Dual(2)),
      )),
      ...
    )
  })
})
