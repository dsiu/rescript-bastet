// prevent Bastet shadowing Float
module Stdlib_Int = Int

open! Bastet

open RescriptMocha.Mocha
open BsChai.Expect.Expect
open BsChai.Expect.Combos.End
open BsJsverify.Verify.Arbitrary
open BsJsverify.Verify.Property

module TupleF = Bastet_Functors.TupleF

let \"<." = Function.Infix.\"<."

describe("Tuple", () => {
  it("preserves heterogeneous argument order when swapping, currying, and composing", () =>
    to_be(
      (("x", 2), "2x", "2x", (2, true)),
      expect((
        Tuple.swap(2, "x"),
        Tuple.curry(((n, s)) => Int.Show.show(n) ++ s, 2, "x"),
        Tuple.uncurry((n, s) => Int.Show.show(n) ++ s, (2, "x")),
        Tuple.Semigroupoid.compose(("middle", true), (2, "other")),
      )),
      ...
    )
  )

  it("formats both fields and applies the function for each field", () => {
    module S = Tuple.Show(Int.Show, Bool.Show)
    to_be(
      ("(2, true)", ("2", true), (2, "x")),
      expect((
        S.show((2, true)),
        Tuple.Biapply.biapply((Int.Show.show, s => s == "x"), (2, "x")),
        Tuple.Biapplicative.bipure(2, "x"),
      )),
      ...
    )
  })

  it("bifolds both fields with their respective callbacks", () => {
    module F = Tuple.Bifoldable.Fold_Map(String.Monoid)
    module P = Tuple.Bifoldable.Fold_Map_Plus(List.Plus)
    let int = Int.Show.show
    let text = s => "[" ++ s ++ "]"
    to_be(
      ("i2[x]", "2[x]i", "2[x]", list{3, 4}),
      expect((
        Tuple.Bifoldable.bifold_left((a, n) => a ++ int(n), (a, s) => a ++ text(s), "i", (2, "x")),
        Tuple.Bifoldable.bifold_right((n, a) => int(n) ++ a, (s, a) => text(s) ++ a, "i", (2, "x")),
        F.fold_map(int, text, (2, "x")),
        P.fold_map(n => list{n + 1}, s => s == "x" ? list{4} : list{}, (2, "x")),
      )),
      ...
    )
  })

  it("bisequences the Cartesian product and stops on either empty side", () => {
    module T = Tuple.Bitraversable(List.Applicative)
    to_be(
      (list{(1, "a"), (1, "b"), (2, "a"), (2, "b")}, list{}, list{}),
      expect((
        T.bisequence((list{1, 2}, list{"a", "b"})),
        T.bisequence((list{}, list{"a"})),
        T.bisequence((list{1}, list{})),
      )),
      ...
    )
  })

  describe("Semigroup", () => {
    module S = Tuple.Semigroup(String.Semigroup, Int.Additive.Semigroup)
    module V = Verify.Semigroup(S)
    property3(
      "should satisfy associativity",
      arb_tuple((arb_string, arb_nat)),
      arb_tuple((arb_string, arb_nat)),
      arb_tuple((arb_string, arb_nat)),
      V.associativity,
    )
  })
  describe("Monoid", () => {
    module M = Tuple.Monoid(String.Monoid, Int.Additive.Monoid)
    module V = Verify.Monoid(M)
    property1("should satisfy identity", arb_tuple((arb_string, arb_nat)), V.identity)
  })
  describe("Functor", () => {
    module V = Verify.Functor(TupleF.String.Functor)
    property1("should satisfy identity", arb_tuple((arb_string, arb_nat)), V.identity)
    property1(
      "should satisfy composition",
      arb_tuple((arb_string, arb_nat)),
      a => V.composition(\"++"("!", ...), Stdlib_Int.toString(_), a),
    )
  })
  describe("Apply", () => {
    module V = Verify.Apply(TupleF.String.Apply)
    it("appends the function log before the value log", () =>
      to_be(("function;value;", 4), expect(
        TupleF.String.Apply.apply(("function;", x => x + 1), ("value;", 3)),
      ), ...)
    )
    property1(
      "should satisfy associative composition",
      arb_tuple((arb_string, arb_nat)),
      n =>
        V.associative_composition(
          ("format;", \"++"("!", ...)),
          ("convert;", Stdlib_Int.toString(_)),
          n,
        ),
    )
  })
  describe("Applicative", () => {
    module V = Verify.Applicative(TupleF.String.Applicative)
    property1("should satisfy identity", arb_tuple((arb_string, arb_nat)), V.identity)
    property1(
      "should satisfy homomorphism",
      arb_tuple((arb_string, arb_nat)),
      V.homomorphism(x => TupleF.String.Functor.map(Stdlib_Int.toString(_), x), ...),
    )
    property1(
      "should satisfy interchange",
      arb_nat,
      V.interchange(("convert;", Stdlib_Int.toString(_)), ...),
    )
  })
  describe("Monad", () => {
    module V = Verify.Monad(TupleF.String.Monad)
    let convert = n => ("convert;", Stdlib_Int.toString(n))
    let format = s => ("format;", s ++ "!")
    property1(
      "should satisfy associativity",
      arb_tuple((arb_string, arb_nat)),
      V.associativity(convert, format, ...),
    )
    property1("should satisfy identity", arb_nat, V.identity(convert, ...))
    property1("should satisfy right identity", arb_tuple((arb_string, arb_nat)), V.right_identity)
  })
  describe("Foldable", () => {
    open TupleF.String.Foldable
    let empty = String.Monoid.empty
    it(
      "should do a left fold",
      () => {
        to_be(123, expect(fold_left(\"+", 0, (empty, 123))), ...)
        to_be(-311, expect(fold_left(\"-", 10, (empty, 321))), ...)
      },
    )
    it("should do a right fold", () => to_be(311, expect(fold_right(\"-", 10, (empty, 321))), ...))
    it(
      "should do a map fold (int)",
      () => {
        module F = Fold_Map(Int.Additive.Monoid)
        to_be(123, expect(F.fold_map(Function.Category.id, (empty, 123))), ...)
      },
    )
    it(
      "should do a map fold (list)",
      () => {
        module F = Fold_Map_Plus(List.Plus)

        to_be(
          list{list{1, 2, 3}},
          expect(F.fold_map(List.Applicative.pure, (empty, list{1, 2, 3}))),
          ...
        )
      },
    )
  })
  describe("Traversable", () => {
    let (traverse, sequence) = {
      open TupleF.String.List.Traversable
      (traverse, sequence)
    }

    it(
      "should traverse the tuple",
      () => {
        let positive_int = x => x >= 0 ? list{x, x + 1} : list{}

        to_be((list{("foo", 123), ("foo", 124)}, list{}), expect((
          traverse(positive_int, ("foo", 123)),
          traverse(positive_int, ("bar", -123)),
        )), ...)
      },
    )
    it(
      "should sequence the tuple",
      () => {
        to_be(list{("foo", 123)}, expect(sequence(("foo", list{123}))), ...)
        to_be(list{}, expect(sequence(("bar", list{}))), ...)
      },
    )
  })
  describe("Eq", () => {
    module E = Tuple.Eq(String.Eq, Int.Eq)
    module V = Verify.Eq(E)
    it("compares both fields", () =>
      to_be((false, false, true), expect((
        E.eq(("same", 1), ("same", 2)),
        E.eq(("left", 1), ("right", 1)),
        E.eq(("same", 1), ("same", 1)),
      )), ...)
    )
    property1("should satisfy reflexivity", arb_tuple((arb_string, arb_nat)), V.reflexivity)
    property2(
      "should satisfy symmetry",
      arb_tuple((arb_string, arb_nat)),
      arb_tuple((arb_string, arb_nat)),
      V.symmetry,
    )
    property3(
      "should satisfy transitivity",
      arb_tuple((arb_string, arb_nat)),
      arb_tuple((arb_string, arb_nat)),
      arb_tuple((arb_string, arb_nat)),
      V.transitivity,
    )
  })
  describe("Bifunctor", () => {
    module V = Verify.Bifunctor(Tuple.Bifunctor)
    it("maps both tuple fields", () =>
      to_be(("left!", 6), expect(Tuple.Bifunctor.bimap(s => s ++ "!", n => n * 2, ("left", 3))), ...)
    )
    property1("should satisfy identity", arb_tuple((arb_string, arb_nat)), V.identity)
    property1(
      "should satisfy composition",
      arb_tuple((arb_string, arb_nat)),
      V.composition(\"++"("!", ...), \"*."(3.0, ...), \"++"("-", ...), Stdlib_Int.toFloat, ...),
    )
  })
})
