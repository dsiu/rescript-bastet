// prevent Bastet shadowing Float
module Stdlib_Float = Float
module Stdlib_Int = Int
module Stdlib_String = String

open Bastet

open RescriptMocha.Mocha
open BsChai.Expect.Expect
open BsChai.Expect.Combos.End
open BsJsverify.Verify.Arbitrary
open BsJsverify.Verify.Property

let (\"<.", \">.") = {
  open Function.Infix
  (\"<.", \">.")
}

describe("Function", () => {
  it("maps reader output without using the reverse transformation", () => {
    module I = Function.Invariant({type t = int})
    let reverse_calls = ref(0)
    let reader = I.imap(n => Stdlib_Int.toString(n + 1), _ => {
      reverse_calls := reverse_calls.contents + 1
      0
    }, n => n * 2)
    to_be(("7", "-3", 0), expect((reader(3), reader(-2), reverse_calls.contents)), ...)
  })

  describe("Functor", () => {
    property1(
      "should satisfy identity",
      arb_nat,
      n => {
        module V = Verify.Compare.Functor(
          Function.Functor({
            type t = int
          }),
          {
            type t<'a> = int => 'a

            let eq = Obj.magic((a, b) => a(n) == b(n))
          },
        )

        V.identity(Stdlib_Int.toString(_))
      },
    )
    property1(
      "should satisfy composition",
      arb_nat,
      n => {
        module V = Verify.Compare.Functor(
          Function.Functor({
            type t = int
          }),
          {
            type t<'a> = int => 'a

            let eq = Obj.magic((a, b) => a(n) == b(n))
          },
        )

        V.composition(\"++"("!", ...), Stdlib_Int.toString(_), \"+"(1, ...))
      },
    )
  })
  describe("Apply", () => {
    property1(
      "should satisfy associative composition",
      arb_nat,
      n => {
        module V = Verify.Compare.Apply(
          Function.Apply({
            type t = int
          }),
          {
            type t<'a> = int => 'a

            let eq = Obj.magic((a, b) => a(n) == b(n))
          },
        )

        V.associative_composition(a => \"+"(a, ...), b => \"-"(b, ...), \"+"(1, ...))
      },
    )
    it(
      "should compose two infix functions (x - x * y)",
      () => {
        module Apply_Fn_Int = Function.Apply({
          type t = int
        })
        module Apply_Util = Functions.Apply(Apply_Fn_Int)
        let fn = Apply_Util.lift2(
          Function.Semigroupoid.compose,
          a => \"-"(a, ...),
          b => \"*"(b, ...),
        )
        to_be(-9, expect(fn(3)(4)), ...)
      },
    )
  })
  describe("Semigroupoid", () =>
    property1(
      "should satisfy associativity",
      arb_nat,
      n => {
        module V = Verify.Semigroupoid(Function.Semigroupoid)
        V.associativity_with(
          (f, g) => {
            let expected = n->Stdlib_Int.toString->Stdlib_String.length
            f(n) == expected + 1 && g(n) == expected + 1
          },
          Stdlib_String.length,
          s => s ++ "!",
          Stdlib_Int.toString(_),
        )
      },
    )
  )
  describe("Category", () =>
    property1(
      "should satisfy identity",
      arb_nat,
      n => {
        module V = Verify.Category(Function.Category)
        V.identity_with((f, g) => f(n) == g(n), Stdlib_Int.toString(_))
      },
    )
  )
  describe("Profunctor", () => {
    property1(
      "should satisfy identity",
      arb_nat,
      n => {
        module V = Verify.Compare.Profunctor(
          Function.Profunctor,
          {
            type t<'a, 'b> = 'a => 'b

            let eq = Obj.magic((a, b) => a(n) == b(n))
          },
        )

        V.identity(Stdlib_Int.toString(_))
      },
    )
    property1(
      "should satisfy composition",
      arb_nat,
      n => {
        module V = Verify.Compare.Profunctor(
          Function.Profunctor,
          {
            type t<'a, 'b> = 'a => 'b

            let eq = Obj.magic((a, b) => a(n) == b(n))
          },
        )

        V.composition(
          Stdlib_Int.toFloat,
          f => Stdlib_Float.toString(f),
          \"*"(4, ...),
          \"++"("!", ...),
          \"*."(2.0, ...),
        )
      },
    )
  })
  describe("Contravariant", () => {
    it("should pass the mapped argument to the original function", () => {
      module V = Function.Contravariant({type t = string})
      let render = V.cmap(Stdlib_String.length, Stdlib_Int.toString(_))
      to_be("4", expect(render("abcd")), ...)
    })
    property1(
      "should satisfy identity",
      arb_nat,
      n => {
        module V = Verify.Compare.Contravariant(
          Function.Contravariant({
            type t = string
          }),
          {
            type t<'a> = 'a => string

            let eq = Obj.magic((a, b) => a(n) == b(n))
          },
        )

        V.identity(Stdlib_Int.toString(_))
      },
    )
    property1(
      "should satisfy composition",
      arb_nat,
      n => {
        module V = Verify.Compare.Contravariant(
          Function.Contravariant({
            type t = string
          }),
          {
            type t<'a> = 'a => string

            let eq = Obj.magic((a, b) => a(n) == b(n))
          },
        )

        V.composition(\"+"(1, ...), Stdlib_Int.toString(_), \"++"("!", ...))
      },
    )
  })
  describe("Bicontravariant", () => {
    it("should map both arguments before calling the original function", () => {
      module V = Function.Bicontravariant({type t = int})
      let combine = V.bicmap(Stdlib_String.length, a => a * 2, (a, b) => a - b)
      to_be(-3, expect(combine("abc", 3)), ...)
    })
    property2(
      "should satisfy identity",
      arb_nat,
      arb_nat,
      (n1, n2) => {
        module V = Verify.Compare.Bicontravariant(
          Function.Bicontravariant({
            type t = int
          }),
          {
            type t<'a, 'b> = ('a, 'b) => int

            let eq = Obj.magic((a, b) => a(n1, n2) == b(n1, n2))
          },
        )

        V.identity(\"+")
      },
    )
    property2(
      "should satisfy composition",
      arb_nat,
      arb_nat,
      (n1, n2) => {
        module V = Verify.Compare.Bicontravariant(
          Function.Bicontravariant({
            type t = int
          }),
          {
            type t<'a, 'b> = ('a, 'b) => int

            let eq = Obj.magic((a, b) => a(n1, n2) == b(n1, n2))
          },
        )

        V.composition(\"+"(1, ...), \"+"(2, ...), \"*"(3, ...), \"*"(4, ...), \"+")
      },
    )
  })
})
