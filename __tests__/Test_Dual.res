open! Bastet

open RescriptMocha.Mocha
open BsChai.Expect.Expect
open BsChai.Expect.Combos.End

describe("Dual", () => {
  it("reverses the underlying append order", () => {
    module M = Dual.Monoid(Bastet.String.Monoid)
    module A = Dual.Monoid_Any({
      type t<'a> = list<'a>
      let append = List.Alt.alt
      let empty = list{}
    })
    to_be(
      (Dual.Dual("secondfirst"), Dual.Dual(""), Dual.Dual(list{3, 1, 2}), Dual.Dual(list{})),
      expect((M.append(Dual.Dual("first"), Dual.Dual("second")), M.empty,
        A.append(Dual.Dual(list{1, 2}), Dual.Dual(list{3})), A.empty)),
      ...
    )
  })

  it("maps, applies, and binds the wrapped payload", () => {
    open Dual
    to_be(
      (Dual("2"), Dual(6), Dual("x"), Dual(5)),
      expect((
        Functor.map(Int.Show.show, Dual(2)),
        Applicative.apply(Dual(x => x * 3), Dual(2)),
        Applicative.pure("x"),
        Monad.flat_map(Dual(2), x => Dual(x + 3)),
      )),
      ...
    )
  })

  it("folds the payload in the specified argument position", () => {
    module FM = Dual.Foldable.Fold_Map(String.Monoid)
    let concat = (a, b) => a ++ b
    to_be(
      ("ix", "xi", "2"),
      expect((
        Dual.Foldable.fold_left(concat, "i", Dual.Dual("x")),
        Dual.Foldable.fold_right(concat, "i", Dual.Dual("x")),
        FM.fold_map(Int.Show.show, Dual.Dual(2)),
      )),
      ...
    )
  })

  it("wraps every traversal result and preserves empty effects", () => {
    module T = Dual.Traversable(Array.Applicative)
    to_be(
      ([Dual.Dual(2), Dual.Dual(3)], [Dual.Dual("a"), Dual.Dual("b")], []),
      expect((
        T.traverse(x => [x, x + 1], Dual.Dual(2)),
        T.sequence(Dual.Dual(["a", "b"])),
        T.sequence(Dual.Dual([])),
      )),
      ...
    )
  })
})
