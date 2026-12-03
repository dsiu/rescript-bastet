// prevent Bastet shadowing Option, Float, Result
module Stdlib_Option = Option
module Stdlib_Float = Float
module Stdlib_Result = Result
module Stdlib_Int = Int

open! Bastet

open RescriptMocha.Mocha
open BsChai.Expect.Expect
open BsChai.Expect.Combos.End
open BsJsverify.Verify.Arbitrary
open BsJsverify.Verify.Property

type arbitrary<'a> = BsJsverify.Verify.Arbitrary.arbitrary<'a>

let (\"<.", \">.") = {
  open Function.Infix
  (\"<.", \">.")
}

let (const, id) = (Function.const, Function.Category.id)

/* This module is here just to test certain properties */
module Toggle = {
  open Interface

  type toggle =
    | Off
    | On

  let to_bool = x =>
    switch x {
    | On => true
    | Off => false
    }

  let from_bool = x => x ? On : Off

  let and_ = (x, y) =>
    switch (x, y) {
    | (On, On) => On
    | _ => Off
    }

  let or_ = (x, y) =>
    switch (x, y) {
    | (Off, Off) => Off
    | _ => On
    }

  let not__ = x =>
    switch x {
    | On => Off
    | Off => On
    }

  module Eq: EQ with type t = toggle = {
    type t = toggle

    let eq = \"=="
  }

  module Ord: ORD with type t = toggle = {
    include Eq

    let compare = unsafe_compare
  }

  module Bounded: BOUNDED with type t = toggle = {
    include Ord

    let top = On

    and bottom = Off
  }

  module Join_Semilattice: JOIN_SEMILATTICE with type t = toggle = {
    type t = toggle

    let join = or_
  }

  module Meet_Semilattice: MEET_SEMILATTICE with type t = toggle = {
    type t = toggle

    let meet = and_
  }

  module Bounded_Join_Semilattice: BOUNDED_JOIN_SEMILATTICE with type t = toggle = {
    include Join_Semilattice

    let bottom = Off
  }

  module Bounded_Meet_Semilattice: BOUNDED_MEET_SEMILATTICE with type t = toggle = {
    include Meet_Semilattice

    let top = On
  }

  module Lattice: LATTICE with type t = toggle = {
    include Join_Semilattice

    include (Meet_Semilattice: MEET_SEMILATTICE with type t := t)
  }

  module Bounded_Lattice: BOUNDED_LATTICE with type t = toggle = {
    include Bounded_Join_Semilattice

    include (Bounded_Meet_Semilattice: BOUNDED_MEET_SEMILATTICE with type t := t)
  }

  module Distributive_Lattice: DISTRIBUTIVE_LATTICE with type t = toggle = {
    include Lattice
  }

  module Bounded_Distributive_Lattice: BOUNDED_DISTRIBUTIVE_LATTICE with type t = toggle = {
    include Bounded_Lattice
  }

  module Heyting_Algebra: HEYTING_ALGEBRA with type t = toggle = {
    include Ord

    include (Bounded_Distributive_Lattice: BOUNDED_DISTRIBUTIVE_LATTICE with type t := t)

    let not = not__

    and implies = (a, b) => or_(not__(a), b)
  }

  module Involutive_Heyting_Algebra: INVOLUTIVE_HEYTING_ALGEBRA with type t = toggle = {
    include Heyting_Algebra
  }

  module Boolean_Algebra: BOOLEAN_ALGEBRA with type t = toggle = {
    include Heyting_Algebra
  }

  let arb_toggle: arbitrary<toggle> = smap(
    from_bool,
    to_bool,
    ~newShow=\">."(\">."(to_bool, x => JSON.stringifyAny(x)), x =>
      Stdlib_Option.getOr(x, "")),
    arb_bool,
  )

  describe("Toggle", () => {
    describe("Join_Semilattice", () => {
      module V = Verify.Join_Semilattice(Join_Semilattice)
      property3("should satisfy associativity", arb_toggle, arb_toggle, arb_toggle, V.associativity)
      property2("should satisfy commutativity", arb_toggle, arb_toggle, V.commutativity)
      property1("should satisfy idempotency", arb_toggle, V.idempotency)
    })
    describe("Meet_Semilattice", () => {
      module V = Verify.Meet_Semilattice(Meet_Semilattice)
      property3("should satisfy associativity", arb_toggle, arb_toggle, arb_toggle, V.associativity)
      property2("should satisfy commutativity", arb_toggle, arb_toggle, V.commutativity)
      property1("should satisfy idempotency", arb_toggle, V.idempotency)
    })
    describe("Bounded_Join_Semilattice", () => {
      module V = Verify.Bounded_Join_Semilattice(Bounded_Join_Semilattice)
      property1("should satisfy identity", arb_toggle, V.identity)
    })
    describe("Bounded_Meet_Semilattice", () => {
      module V = Verify.Bounded_Meet_Semilattice(Bounded_Meet_Semilattice)
      property1("should satisfy identity", arb_toggle, V.identity)
    })
    describe("Lattice", () => {
      module V = Verify.Lattice(Lattice)
      property2("should satisfy absorption", arb_toggle, arb_toggle, V.absorption)
    })
    describe("Bounded_Lattice", () => {
      module V = Verify.Bounded_Lattice(Bounded_Lattice)
      property2("should satisfy absorption", arb_toggle, arb_toggle, V.absorption)
    })
    describe("Distributive_Lattice", () => {
      module V = Verify.Distributive_Lattice(Distributive_Lattice)
      property3(
        "should satisfy distributivity",
        arb_toggle,
        arb_toggle,
        arb_toggle,
        V.distributivity,
      )
    })
    describe("Bounded_Distributive_Lattice", () => {
      module V = Verify.Bounded_Distributive_Lattice(Bounded_Distributive_Lattice)
      property3(
        "should satisfy distributivity",
        arb_toggle,
        arb_toggle,
        arb_toggle,
        V.distributivity,
      )
    })
    describe("Heyting_Algebra", () => {
      module V = Verify.Heyting_Algebra(Heyting_Algebra)
      property1("should satisfy pseudocomplement", arb_toggle, V.pseudocomplement)
      property3(
        "should satisfy relative pseudocomplement",
        arb_toggle,
        arb_toggle,
        arb_toggle,
        V.relative_pseudocomplement,
      )
    })
    describe("Involutive_Heyting_Algebra", () => {
      module V = Verify.Involutive_Heyting_Algebra(Involutive_Heyting_Algebra)
      property1("should satisfy involution", arb_toggle, V.involution)
    })
    describe("Boolean_Algebra", () => {
      module V = Verify.Boolean_Algebra(Boolean_Algebra)
      property1("should satisfy the law of excluded middle", arb_toggle, V.excluded_middle)
    })
  })
}

let arb_result: (arbitrary<'a>, arbitrary<'b>) => arbitrary<Stdlib_Result.t<'a, 'b>> = (
  arb_ok,
  arb_error,
) =>
  smap(
    e =>
      switch e {
      | Types.Left(l) => Error(l)
      | Types.Right(r) => Ok(r)
      },
    e =>
      switch e {
      | Ok(r) => Types.Right(r)
      | Error(l) => Types.Left(l)
      },
    ~newShow=a =>
      switch a {
      | Ok(a') => "Ok(" ++ (Stdlib_Option.getOr(JSON.stringifyAny(a'), "") ++ ")")
      | Error(a') => "Error(" ++ (Stdlib_Option.getOr(JSON.stringifyAny(a'), "") ++ ")")
      },
    arb_either(arb_error, arb_ok),
  )

describe("Result", () => {
  describe("Semigroup", () => {
    module Semigroup = Result.Semigroup(
      {
        type t = string
      },
      Int.Additive.Semigroup,
    )

    module V = Verify.Semigroup(Semigroup)
    property3(
      "should satisfy associativity",
      arb_result(arb_nat, arb_string),
      arb_result(arb_nat, arb_string),
      arb_result(arb_nat, arb_string),
      V.associativity,
    )
  })
  describe("Functor", () => {
    module V = Verify.Functor(Functors.ResultF.String.Functor)
    property1("should satisfy identity", arb_result(arb_nat, arb_string), V.identity)
    property1(
      "should satisfy composition",
      arb_result(arb_nat, arb_string),
      V.composition(\"++"("!", ...), Stdlib_Int.toString(_), ...),
    )
  })
  describe("Bifunctor", () => {
    module V = Verify.Bifunctor(Result.Bifunctor)
    it("applies the mapper for the selected constructor", () => {
      let map = Result.Bifunctor.bimap(n => n + 1, s => s ++ "!", ...)
      to_be((Ok(4), Error("failure!")), expect((map(Ok(3)), map(Error("failure")))), ...)
    })
    property1("should satisfy identity", arb_result(arb_string, arb_nat), V.identity)
    property1(
      "should satisfy composition",
      arb_result(arb_string, arb_nat),
      V.composition(\"++"("!", ...), \"*."(3.0, ...), \"++"("-", ...), Stdlib_Int.toFloat, ...),
    )
  })
  describe("Apply", () => {
    module V = Verify.Apply(Functors.ResultF.String.Apply)
    it("prefers the function error when both inputs fail", () =>
      to_be(Error("function"), expect(
        Functors.ResultF.String.Apply.apply(Error("function"), Error("value")),
      ), ...)
    )
    property1(
      "should satisfy associative composition",
      arb_result(arb_nat, arb_string),
      n => V.associative_composition(Ok(\"++"("!", ...)), Ok(Stdlib_Int.toString(_)), n),
    )
  })
  describe("Applicative", () => {
    module V = Verify.Applicative(Functors.ResultF.String.Applicative)
    property1("should satisfy identity", arb_result(arb_nat, arb_string), V.identity)
    property1(
      "should satisfy homomorphism",
      arb_result(arb_nat, arb_string),
      V.homomorphism(x => Functors.ResultF.String.Functor.map(Stdlib_Int.toString(_), x), ...),
    )
    property1("should satisfy interchange", arb_nat, V.interchange(Ok(Stdlib_Int.toString(_)), ...))
  })
  describe("Monad", () => {
    module V = Verify.Monad(Functors.ResultF.String.Monad)
    let pure = Functors.ResultF.String.Applicative.pure
    property1(
      "should satisfy associativity",
      arb_result(arb_nat, arb_string),
      V.associativity(\"<."(pure, Stdlib_Int.toString(_)), \"<."(pure, \"++"("!", ...)), ...),
    )
    property1("should satisfy identity", arb_nat, V.identity(\"<."(pure, Stdlib_Int.toString(_)), ...))
    property1("should satisfy right identity", arb_result(arb_nat, arb_string), V.right_identity)
  })
  describe("Alt", () => {
    module V = Verify.Alt(Functors.ResultF.String.Alt)
    it("keeps a successful left value and otherwise uses the right result", () => {
      let alt = Functors.ResultF.String.Alt.alt
      to_be((Ok(1), Ok(2), Error("right")), expect((
        alt(Ok(1), Ok(2)),
        alt(Error("left"), Ok(2)),
        alt(Error("left"), Error("right")),
      )), ...)
    })
    property3(
      "should satisfy associativity",
      arb_result(arb_nat, arb_string),
      arb_result(arb_nat, arb_string),
      arb_result(arb_nat, arb_string),
      V.associativity,
    )
    property2(
      "should satisfy distributivity",
      arb_result(arb_nat, arb_string),
      arb_result(arb_nat, arb_string),
      V.distributivity(Stdlib_Int.toString(_), ...),
    )
  })
  describe("Extend", () => {
    module V = Verify.Extend(Functors.ResultF.Bool.Extend)
    property1(
      "should satisfy associativity",
      arb_result(arb_nat, arb_bool),
      V.associativity(
        Result.result(f => Stdlib_Float.toString(f), const(String.Monoid.empty, ...), ...),
        Result.result(Stdlib_Int.toFloat, const(Float.Additive.Monoid.empty, ...), ...),
        ...
      ),
    )
    ()
  })
  describe("Show", () =>
    it(
      "should show the either value",
      () => {
        to_be("true", expect(Functors.ResultF.Bool.Int.Show.show(Ok(true))))
        to_be("123", expect(Functors.ResultF.Bool.Int.Show.show(Error(123))))
      },
    )
  )
  describe("Eq", () =>
    it(
      "should compare two either values for equality",
      () => {
        module E = Result.Eq(Int.Eq, Int.Eq)
        let eq = Functors.ResultF.Float.Int.Eq.eq
        to_be(true, expect(eq(Error(123), Error(123))))
        to_be(false, expect(eq(Error(123), Error(456))))
        to_be(true, expect(eq(Ok(12.3), Ok(12.3))))
        to_be(false, expect(eq(Ok(12.3), Ok(45.6))))
        to_be(false, expect(eq(Error(123), Ok(45.6))))
        to_be(false, expect(E.eq(Error(123), Ok(123))))
        to_be(false, expect(E.eq(Ok(123), Error(123))))
      },
    )
  )
  describe("Ord", () =>
    it(
      "should compare two either values for equality",
      () => {
        module E = Result.Ord(Int.Ord, Int.Ord)
        let compare = Functors.ResultF.Float.Int.Ord.compare
        to_be(#equal_to, expect(compare(Error(123), Error(123))))
        to_be(#less_than, expect(compare(Error(123), Error(456))))
        to_be(#equal_to, expect(compare(Ok(12.3), Ok(12.3))))
        to_be(#less_than, expect(compare(Ok(12.3), Ok(45.6))))
        to_be(#less_than, expect(compare(Error(123), Ok(45.6))))
        to_be(#less_than, expect(E.compare(Error(123), Ok(123))))
        to_be(#greater_than, expect(E.compare(Ok(123), Error(123))))
      },
    )
  )
  describe("Bounded", () => {
    let bottom = Stdlib_Float.Constants.minValue
    let top = Stdlib_Float.Constants.maxValue
    let min_int = Stdlib_Int.Constants.minValue
    let max_int = Stdlib_Int.Constants.maxValue
    let half_span = (top -. bottom) /. 2.0
    // Generate and shrink in a small range so jsverify cannot overflow its symmetric span.
    let arb_bounded_float = smap(
      sample => bottom +. (sample +. 1.0) *. half_span,
      value => (value -. bottom) /. half_span -. 1.0,
      ~newShow=Stdlib_Float.toString(_),
      arb_float(-1.0, 1.0),
    )
    module Bounds = Result.Bounded(Int.Bounded, Float.Bounded)
    module V = Verify.Bounded(Bounds)
    property1("should satisfy bounded", arb_result(arb_int(min_int, max_int), arb_bounded_float), result => {
      let in_range = switch result {
      | Ok(_) => true
      | Error(value) => value >= bottom && value <= top
      }
      in_range && V.bounded(result)
    })
    it("should use the outer constructor endpoints and contain both payload ranges", () => {
      to_be((Error(bottom), Ok(max_int), true), expect((
        Bounds.bottom,
        Bounds.top,
        V.bounded(Error(bottom)) && V.bounded(Error(top)) &&
        V.bounded(Ok(min_int)) && V.bounded(Ok(max_int)),
      )), ...)
    })
  })
  describe("Join_Semilattice", () => {
    module V = Verify.Join_Semilattice(
      Result.Many_Valued_Logic.Join_Semilattice(Bool.Join_Semilattice, Toggle.Join_Semilattice),
    )
    property3(
      "should satisfy associativity",
      arb_result(arb_bool, Toggle.arb_toggle),
      arb_result(arb_bool, Toggle.arb_toggle),
      arb_result(arb_bool, Toggle.arb_toggle),
      V.associativity,
    )
    property2(
      "should satisfy commutativity",
      arb_result(arb_bool, Toggle.arb_toggle),
      arb_result(arb_bool, Toggle.arb_toggle),
      V.commutativity,
    )
    property1("should satisfy idempotency", arb_result(arb_bool, Toggle.arb_toggle), V.idempotency)
  })
  describe("Meet_Semilattice", () => {
    module V = Verify.Meet_Semilattice(
      Result.Many_Valued_Logic.Meet_Semilattice(Bool.Meet_Semilattice, Toggle.Meet_Semilattice),
    )
    property3(
      "should satisfy associativity",
      arb_result(arb_bool, Toggle.arb_toggle),
      arb_result(arb_bool, Toggle.arb_toggle),
      arb_result(arb_bool, Toggle.arb_toggle),
      V.associativity,
    )
    property2(
      "should satisfy commutativity",
      arb_result(arb_bool, Toggle.arb_toggle),
      arb_result(arb_bool, Toggle.arb_toggle),
      V.commutativity,
    )
    property1("should satisfy idempotency", arb_result(arb_bool, Toggle.arb_toggle), V.idempotency)
  })
  describe("Bounded_Join_Semilattice", () => {
    module V = Verify.Bounded_Join_Semilattice(
      Result.Many_Valued_Logic.Bounded_Join_Semilattice(
        Bool.Bounded_Join_Semilattice,
        Toggle.Bounded_Join_Semilattice,
      ),
    )
    property1("should satisfy identity", arb_result(arb_bool, Toggle.arb_toggle), V.identity)
  })
  describe("Bounded_Meet_Semilattice", () => {
    module V = Verify.Bounded_Meet_Semilattice(
      Result.Many_Valued_Logic.Bounded_Meet_Semilattice(
        Bool.Bounded_Meet_Semilattice,
        Toggle.Bounded_Meet_Semilattice,
      ),
    )
    property1("should satisfy identity", arb_result(arb_bool, Toggle.arb_toggle), V.identity)
  })
  describe("Lattice", () => {
    module V = Verify.Lattice(Result.Many_Valued_Logic.Lattice(Bool.Lattice, Toggle.Lattice))
    property2(
      "should satisfy absorption",
      arb_result(arb_bool, Toggle.arb_toggle),
      arb_result(arb_bool, Toggle.arb_toggle),
      V.absorption,
    )
  })
  describe("Bounded_Lattice", () => {
    module V = Verify.Bounded_Lattice(
      Result.Many_Valued_Logic.Bounded_Lattice(Bool.Bounded_Lattice, Toggle.Bounded_Lattice),
    )
    property2(
      "should satisfy absorption",
      arb_result(arb_bool, Toggle.arb_toggle),
      arb_result(arb_bool, Toggle.arb_toggle),
      V.absorption,
    )
  })
  describe("Distributive_Lattice", () => {
    module V = Verify.Distributive_Lattice(
      Result.Many_Valued_Logic.Distributive_Lattice(
        Bool.Distributive_Lattice,
        Toggle.Distributive_Lattice,
      ),
    )
    property3(
      "should satisfy distributivity",
      arb_result(arb_bool, Toggle.arb_toggle),
      arb_result(arb_bool, Toggle.arb_toggle),
      arb_result(arb_bool, Toggle.arb_toggle),
      V.distributivity,
    )
  })
  describe("Bounded_Distributive_Lattice", () => {
    module V = Verify.Bounded_Distributive_Lattice(
      Result.Many_Valued_Logic.Bounded_Distributive_Lattice(
        Bool.Bounded_Distributive_Lattice,
        Toggle.Bounded_Distributive_Lattice,
      ),
    )
    property3(
      "should satisfy distributivity",
      arb_result(arb_bool, Toggle.arb_toggle),
      arb_result(arb_bool, Toggle.arb_toggle),
      arb_result(arb_bool, Toggle.arb_toggle),
      V.distributivity,
    )
  })
  describe("Heyting_Algebra", () => {
    module V = Verify.Heyting_Algebra(
      Result.Many_Valued_Logic.Heyting_Algebra(Bool.Heyting_Algebra, Toggle.Heyting_Algebra),
    )
    property1(
      "should satisfy pseudocomplement",
      arb_result(arb_bool, Toggle.arb_toggle),
      V.pseudocomplement,
    )
    property3(
      "should satisfy relative pseudocomplement",
      arb_result(arb_bool, Toggle.arb_toggle),
      arb_result(arb_bool, Toggle.arb_toggle),
      arb_result(arb_bool, Toggle.arb_toggle),
      V.relative_pseudocomplement,
    )
  })
  describe("Involutive_Heyting_Algebra", () => {
    module V = Verify.Involutive_Heyting_Algebra(
      Result.Many_Valued_Logic.Involutive_Heyting_Algebra(
        Bool.Involutive_Heyting_Algebra,
        Toggle.Involutive_Heyting_Algebra,
      ),
    )
    property1("should satisfy involution", arb_result(arb_bool, Toggle.arb_toggle), V.involution)
  })

  it("preserves payloads and tag ordering in the finite many-valued logic instances", () => {
    module I = Result.Many_Valued_Logic.Involutive_Heyting_Algebra(
      Bool.Involutive_Heyting_Algebra,
      Toggle.Involutive_Heyting_Algebra,
    )
    module B = Result.Many_Valued_Logic.Boolean_Algebra(Bool.Boolean_Algebra, Toggle.Boolean_Algebra)
    let values = [Error(Toggle.Off), Error(Toggle.On), Ok(false), Ok(true)]
    let row = (eq, compare, join, meet, implies, a, b) => (
      eq(a, b), compare(a, b), join(a, b), meet(a, b), implies(a, b),
    )
    let observations = values->Stdlib.Array.mapWithIndex((a, i) =>
      values->Stdlib.Array.mapWithIndex((b, j) => {
        let expected = (
          (i < 2) == (j < 2),
          i < 2 && j >= 2 ? #less_than : i >= 2 && j < 2 ? #greater_than : #equal_to,
          Stdlib.Array.get(values, i > j ? i : j)->Stdlib.Option.getOrThrow,
          Stdlib.Array.get(values, i < j ? i : j)->Stdlib.Option.getOrThrow,
          Stdlib.Array.get(values, 3 - i > j ? 3 - i : j)->Stdlib.Option.getOrThrow,
        )
        (
          row(I.eq, I.compare, I.join, I.meet, I.implies, a, b) == expected,
          row(B.eq, B.compare, B.join, B.meet, B.implies, a, b) == expected,
        )
      })
    )
    to_be(
      Stdlib.Array.make(~length=4, Stdlib.Array.make(~length=4, (true, true))),
      expect(observations),
      ...
    )
  })

  describe("Boolean_Algebra", () => {
    module Logic = Result.Many_Valued_Logic.Boolean_Algebra(Bool.Boolean_Algebra, Toggle.Boolean_Algebra)
    it("preserves the intended payload when negation crosses constructors", () =>
      to_be((Error(Toggle.Off), Error(Toggle.On), Ok(false), Ok(true)), expect((
        Logic.not(Ok(true)),
        Logic.not(Ok(false)),
        Logic.not(Error(On)),
        Logic.not(Error(Off)),
      )), ...)
    )
    module V = Verify.Compare.Boolean_Algebra(
      Logic,
      Result.Many_Valued_Logic.Quasireflexive_Eq(Bool.Boolean_Algebra, Toggle.Boolean_Algebra),
    )

    property1(
      "should satisfy the law of excluded middle",
      arb_result(arb_bool, Toggle.arb_toggle),
      V.excluded_middle,
    )
  })
  describe("Nested_Many_Valued_Logic", () => {
    module H4 = Result.Many_Valued_Logic.Boolean_Algebra(Bool.Boolean_Algebra, Bool.Boolean_Algebra)
    module H8 = Result.Many_Valued_Logic.Boolean_Algebra(H4, H4)
    module V8 = Verify.Heyting_Algebra(H8)
    module B8 = Verify.Compare.Boolean_Algebra(H8, H8)
    module I8 = Verify.Compare.Involutive_Heyting_Algebra(H8, H8)
    module I8Fine = Verify.Compare.Involutive_Heyting_Algebra(H8, Result.Eq(H4, H4))

    let arb_h4 = arb_result(arb_bool, arb_bool)
    let arb_h8 = arb_result(arb_h4, arb_h4)

    let h4_values: array<Stdlib_Result.t<bool, bool>> = [
      Error(false),
      Error(true),
      Ok(false),
      Ok(true),
    ]
    let h8_values: array<H8.t> = Stdlib.Array.concat(
      h4_values->Stdlib.Array.map(v => Error(v)),
      h4_values->Stdlib.Array.map(v => Ok(v)),
    )

    it("flips tags for intermediate values in nested H8 and satisfies all 512 triples", () => {
      let mid_ok = Ok(Error(true))
      let mid_err = Error(Error(true))
      let all_unary = h8_values->Stdlib.Array.every(a =>
        V8.pseudocomplement(a) &&
        B8.excluded_middle(a) &&
        I8.involution(a) &&
        I8Fine.involution(a)
      )
      let all_triples = h8_values->Stdlib.Array.every(a =>
        h8_values->Stdlib.Array.every(b =>
          h8_values->Stdlib.Array.every(c => V8.relative_pseudocomplement(a, b, c))
        )
      )
      to_be(
        (Error(Ok(true)), Ok(Ok(true)), true, true, true, true),
        expect((
          H8.not(mid_ok),
          H8.not(mid_err),
          V8.relative_pseudocomplement(mid_ok, H8.bottom, H8.top),
          B8.excluded_middle(mid_err),
          all_unary,
          all_triples,
        )),
        ...
      )
    })

    property1("should satisfy strict pseudocomplement on nested H8", arb_h8, V8.pseudocomplement)
    property3(
      "should satisfy relative pseudocomplement on nested H8",
      arb_h8,
      arb_h8,
      arb_h8,
      V8.relative_pseudocomplement,
    )
    property1("should satisfy excluded middle on nested H8", arb_h8, B8.excluded_middle)
    property1("should satisfy involution on nested H8", arb_h8, I8.involution)

    it("flips intermediate elements when sub-algebra uses strict equality with >2 values", () => {
      module Chain3: Interface.HEYTING_ALGEBRA with type t = int = {
        type t = int
        let eq = (a, b) => a == b
        let compare = (a, b) => a < b ? #less_than : a > b ? #greater_than : #equal_to
        let join = (a, b) => a >= b ? a : b
        let meet = (a, b) => a <= b ? a : b
        let bottom = 0
        let top = 2
        let not = a => a == 0 ? 2 : 0
        let implies = (a, b) => a <= b ? 2 : b
      }
      module H6 = Result.Many_Valued_Logic.Heyting_Algebra(Chain3, Chain3)
      module V6 = Verify.Heyting_Algebra(H6)
      module B6 = Verify.Compare.Boolean_Algebra(H6, H6)
      let elems: array<H6.t> = [Error(0), Error(1), Error(2), Ok(0), Ok(1), Ok(2)]
      let all_unary = elems->Stdlib.Array.every(a =>
        V6.pseudocomplement(a) && B6.excluded_middle(a)
      )
      let all_triples = elems->Stdlib.Array.every(a =>
        elems->Stdlib.Array.every(b =>
          elems->Stdlib.Array.every(c => V6.relative_pseudocomplement(a, b, c))
        )
      )
      to_be(
        (Error(0), Ok(2), true, true),
        expect((H6.not(Ok(1)), H6.not(Error(1)), all_unary, all_triples)),
        ...
      )
    })
  })
  describe("Result_Utilities", () => {
    it("classifies both tags without interpreting their payloads", () =>
      to_be(
        (true, false, false, true),
        expect((Result.is_ok(Ok(false)), Result.is_error(Ok(false)),
          Result.is_ok(Error(true)), Result.is_error(Error(true)))),
        ...
      )
    )

    it("extracts matching payloads and rejects the opposite tag", () => {
      let rejects = f =>
        try {
          f()->ignore
          false
        } catch {
        | Invalid_argument(_) => true
        }
      to_be(
        (7, "failed", true, true),
        expect((
          Result.Unsafe.from_ok(Ok(7)),
          Result.Unsafe.from_error(Error("failed")),
          rejects(() => Result.Unsafe.from_ok(Error("failed"))),
          rejects(() => Result.Unsafe.from_error(Ok(7))),
        )),
        ...
      )
    })

    it("tags every alternative and preserves left bias when the Alt is Option", () => {
      module All = Result.Choose(List.Alt)
      module First = Result.Choose(Option.Alt)
      to_be(
        (list{Ok(1), Ok(2), Error("a"), Error("b")}, Some(Ok(1)), Some(Error("a")), None),
        expect((
          All.choose(list{1, 2}, list{"a", "b"}),
          First.choose(Some(1), Some("a")),
          First.choose(None, Some("a")),
          First.choose(None, None),
        )),
        ...
      )
    })

    it("folds only Ok but bifolds the payload of either tag", () => {
      module F = Result.Foldable({type t = string})
      module FM = F.Fold_Map(String.Monoid)
      module FA = F.Fold_Map_Any({
        type t<'a> = list<'a>
        let append = List.Alt.alt
        let empty = list{}
      })
      module FP = F.Fold_Map_Plus(Option.Plus)
      let right = (value, acc) => Int.Show.show(value) ++ acc
      let left = (acc, value) => acc ++ Int.Show.show(value)
      let concat = (a, b) => a ++ b
      to_be(
        (("i2", "i"), ("2i", "i"), ("2", ""), (list{2}, list{}), (Some(2), None),
          ("i2", "ibad"), ("2i", "badi")),
        expect((
          (F.fold_left(left, "i", Ok(2)), F.fold_left(left, "i", Error("bad"))),
          (F.fold_right(right, "i", Ok(2)), F.fold_right(right, "i", Error("bad"))),
          (FM.fold_map(Int.Show.show, Ok(2)), FM.fold_map(Int.Show.show, Error("bad"))),
          (FA.fold_map(x => list{x}, Ok(2)), FA.fold_map(x => list{x}, Error("bad"))),
          (FP.fold_map(Option.Applicative.pure, Ok(2)), FP.fold_map(Option.Applicative.pure, Error("bad"))),
          (Result.Bifoldable.bifold_left(left, concat, "i", Ok(2)),
            Result.Bifoldable.bifold_left(left, concat, "i", Error("bad"))),
          (Result.Bifoldable.bifold_right(right, concat, "i", Ok(2)),
            Result.Bifoldable.bifold_right(right, concat, "i", Error("bad"))),
        )),
        ...
      )
    })

    it("sequences every alternative and leaves unfocused errors intact", () => {
      module T = Result.Traversable({type t = string}, List.Applicative)
      module B = Result.Bitraversable(List.Applicative)
      to_be(
        ((list{Ok(1), Ok(2)}, list{}, list{Error("bad")}),
          (list{Ok(1), Ok(2)}, list{Error("a"), Error("b")}, list{})),
        expect((
          (T.sequence(Ok(list{1, 2})), T.sequence(Ok(list{})), T.sequence(Error("bad"))),
          (B.bisequence(Ok(list{1, 2})), B.bisequence(Error(list{"a", "b"})),
            B.bisequence(Error(list{}))),
        )),
        ...
      )
    })

    it("maps exactly the active tag into each bifold result type", () => {
      module M = Result.Bifoldable.Fold_Map(String.Monoid)
      module A = Result.Bifoldable.Fold_Map_Any({
        type t<'a> = list<'a>
        let append = List.Alt.alt
        let empty = list{}
      })
      module P = Result.Bifoldable.Fold_Map_Plus(Option.Plus)
      let render = n => "ok:" ++ Int.Show.show(n)
      let annotate = s => "error:" ++ s
      to_be(
        (("ok:2", "error:bad"), (list{3}, list{0}), (Some(3), None)),
        expect((
          (M.fold_map(render, annotate, Ok(2)), M.fold_map(render, annotate, Error("bad"))),
          (A.fold_map(n => list{n + 1}, _ => list{0}, Ok(2)),
            A.fold_map(n => list{n + 1}, _ => list{0}, Error("bad"))),
          (P.fold_map(n => Some(n + 1), _ => None, Ok(2)),
            P.fold_map(n => Some(n + 1), _ => None, Error("bad"))),
        )),
        ...
      )
    })

    let errResult: Stdlib_Result.t<int, string> = Stdlib_Result.Error("ERROR")
    let okResult: Stdlib_Result.t<int, string> = Stdlib_Result.Ok(4)
    let someFloat = Some(5.0)
    describe(
      "Hush",
      () => {
        it("should convert Error result to None", () => to_be(None, expect(Result.hush(errResult))))
        it(
          "should convert Success result to Some",
          () => to_be(Some(4), expect(Result.hush(okResult))),
        )
      },
    )
    describe(
      "Note",
      () => {
        it(
          "should convert None to Error result",
          () => to_be(Stdlib_Result.Error("ERROR"), expect(Result.note("ERROR", None))),
        )
        it(
          "should convert Some to Ok result",
          () => to_be(Stdlib_Result.Ok(5.0), expect(Result.note("ERROR", someFloat))),
        )
      },
    )
  })
})
