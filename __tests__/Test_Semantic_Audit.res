// Audit-specific regression tests and compile witnesses.
//
// This file is intentionally not a full copy of the original Bastet test suite.
// The generated law suites and translated original JS tests cover the broad
// module behavior. These tests lock down extra audit findings: public functor
// instantiation, argument-order traps, edge cases not directly tested upstream,
// and documented ReScript-target decisions.

module Stdlib_Array = Array
module Stdlib_Date = Date
module Stdlib_Dict = Dict
module Stdlib_Int = Int
module Stdlib_List = List
module Stdlib_Option = Option
module Stdlib_Result = Result
module Stdlib_String = String

open! Bastet

open RescriptMocha.Mocha
open BsChai.Expect.Expect
open BsChai.Expect.Combos.End

module StringType: Interface.TYPE with type t = string = {
  type t = string
}

module IntType: Interface.TYPE with type t = int = {
  type t = int
}

module ArrayOptionTraversable = Array.Traversable(Option.Applicative)
module ListOptionTraversable = List.Traversable(Option.Applicative)
module OptionArrayTraversable = Option.Traversable(Array.Applicative)
module ResultStringApplicative = Result.Applicative(StringType)
module ResultStringMonad = Result.Monad(StringType)
module ResultIntStringOrd = Result.Ord(Int.Ord, String.Ord)
module ResultArrayTraversable = Result.Traversable(StringType, Array.Applicative)
module ResultArrayBitraversable = Result.Bitraversable(Array.Applicative)
module TupleIntApplicative = Tuple.Applicative(Int.Additive.Monoid)
module TupleIntMonad = Tuple.Monad(Int.Additive.Monoid)
module TupleArrayBitraversable = Tuple.Bitraversable(Array.Applicative)
module DictOptionTraversable = Dict.Traversable(Option.Applicative)
module EndoIntMonoid = Endo.Monoid
module DualStringMonoid = Dual.Monoid(String.Monoid)
module PPXOption = PPX_Let.Make(Option.Monad)

let force_type_witnesses = () => {
  let arraySequence = ArrayOptionTraversable.sequence([Some(1), Some(2)])
  let listSequence = ListOptionTraversable.sequence(list{Some(1), Some(2)})
  let optionTraverse = OptionArrayTraversable.traverse(x => [x + 1], Some(1))
  let resultPure = ResultStringApplicative.pure(1)
  let resultFlatMap = ResultStringMonad.flat_map(Ok(1), x => Ok(x + 1))
  let resultTraverse = ResultArrayTraversable.traverse(x => [x + 1], Ok(1))
  let resultBitraverse = ResultArrayBitraversable.bitraverse(x => [x + 1], x => [x ++ "!"], Error("x"))
  let tuplePure = TupleIntApplicative.pure(1)
  let tupleFlatMap = TupleIntMonad.flat_map((1, 2), x => (3, x + 1))
  let tupleBitraverse = TupleArrayBitraversable.bitraverse(x => [x + 1], x => [x ++ "!"], (1, "x"))
  let dictSequence = DictOptionTraversable.sequence(Dict.unsafe_from_object({"a": Some(1)}))
  let endo = EndoIntMonoid.append(Endo.Endo(x => x + 1), Endo.Endo(x => x * 2))
  let dual = DualStringMonoid.append(Dual.Dual("a"), Dual.Dual("b"))
  let ppx = PPXOption.Let_syntax.bind(Some(1), x => Some(x + 1))

  (
    arraySequence,
    listSequence,
    optionTraverse,
    resultPure,
    resultFlatMap,
    resultTraverse,
    resultBitraverse,
    tuplePure,
    tupleFlatMap,
    tupleBitraverse,
    dictSequence,
    endo,
    dual,
    ppx,
  )
}

describe("Semantic audit regressions", () => {
  describe("compile witnesses", () =>
    it("should instantiate representative public functors", () =>
      force_type_witnesses()->ignore
    )
  )

  describe("Interface", () => {
    it("distinguishes strict from inclusive ordering on less, equal, and greater pairs", () => {
      module O = Interface.Ordering(Int.Ord)
      let outcomes = (a, b) => (
        O.less_than(a, b), O.less_than_or_equal(a, b),
        O.greater_than(a, b), O.greater_than_or_equal(a, b),
      )
      to_be(
        ((true, true, false, false), (false, true, false, true), (false, false, true, true)),
        expect((outcomes(1, 2), outcomes(2, 2), outcomes(2, 1))),
        ...
      )
    })

    it("should preserve ordering conversion and inversion", () =>
      to_be((#less_than, #greater_than, #equal_to, #less_than, #greater_than), expect((
        Interface.int_to_ordering(-1),
        Interface.invert(#less_than),
        Interface.invert(#equal_to),
        Interface.invert(#greater_than),
        Interface.unsafe_compare(2, 1),
      )), ...)
    )
  })

  describe("Verify associativity", () => {
    it("should reject subtraction for Semigroup and Group", () => {
      module Subtraction = {
        type t = int
        let append = (a, b) => a - b
        let empty = 0
        let inverse = a => -a
      }
      module Semigroup = Verify.Semigroup(Subtraction)
      module Group = Verify.Group(Subtraction)
      to_be((false, false), expect((
        Semigroup.associativity(9, 4, 2),
        Group.associativity(9, 4, 2),
      )), ...)
    })

    it("should reject concatenation with a reversed right operand for Semigroup_Any, Group_Any, and Alt", () => {
      module ReverseAppend = {
        type t<'a> = list<'a>
        let append = (xs, ys) => Stdlib_List.concat(xs, Stdlib_List.reverse(ys))
        let empty = list{}
        let inverse = Stdlib_List.reverse
        let map = (f, xs) => Stdlib_List.map(xs, f)
        let alt = append
      }
      module Semigroup = Verify.Semigroup_Any(ReverseAppend)
      module Group = Verify.Group_Any(ReverseAppend)
      module Alt = Verify.Alt(ReverseAppend)
      let a = list{1}
      let b = list{2}
      let c = list{3}
      to_be((false, false, false), expect((
        Semigroup.associativity(a, b, c),
        Group.associativity(a, b, c),
        Alt.associativity(a, b, c),
      )), ...)
    })
  })

  describe("Verify Monad right identity", () => {
    it("should reject flat_map that drops the input tail", () => {
      module DropTail = {
        include Array.Monad
        let flat_map = (xs, f) =>
          switch Stdlib_Array.get(xs, 0) {
          | Some(x) => f(x)
          | None => []
          }
      }
      module Bad = Verify.Monad(DropTail)
      module Good = Verify.Monad(Array.Monad)
      to_be((false, true), expect((
        Bad.right_identity([1, 2]),
        Good.right_identity([1, 2]),
      )), ...)
    })

    describe("Verify Monad Plus", () => {
      it("distinguishes distributive append from choice that commits before binding", () => {
        module List_Plus = {
          include List.Monad
          let alt = List.Plus.alt
          let empty = List.Plus.empty
        }
        module Option_Plus = {
          include Option.Monad
          let alt = Option.Plus.alt
          let empty = Option.Plus.empty
        }
        module Z = Verify.Monad_Zero(List_Plus)
        module L = Verify.Monad_Plus(List_Plus)
        module O = Verify.Monad_Plus(Option_Plus)
        to_be(
          (true, true, true, false),
          expect((
            Z.annihalation(x => list{x, x + 1}),
            L.distributivity(x => list{x, x + 1}, list{1, 2}, list{3}),
            O.distributivity(x => Some(x + 1), Some(0), Some(2)),
            O.distributivity(x => x > 0 ? Some(x + 1) : None, Some(0), Some(2)),
          )),
          ...
        )
      })
    })

    it("should reject flat_map that discards an existing writer log", () => {
      module DropLog = {
        include TupleIntMonad
        let flat_map = ((_, x), f) => f(x)
      }
      module Bad = Verify.Monad(DropLog)
      module Good = Verify.Monad(TupleIntMonad)
      to_be((false, true), expect((
        Bad.right_identity((7, 3)),
        Good.right_identity((7, 3)),
      )), ...)
    })
  })

  describe("Verify Eq", () => {
    it("should reject a relation whose equal pairs do not imply equal endpoints", () => {
      module Close = {
        type t = int
        let eq = (a, b) => abs(a - b) <= 1
      }
      module V = Verify.Eq(Close)
      to_be((true, true, false), expect((Close.eq(1, 2), Close.eq(2, 3), V.transitivity(1, 2, 3))), ...)
    })
  })

  describe("Verify Ord", () => {
    it("should reject a comparator that claims both operands are greater", () => {
      module BothGreater = {
        include Int.Ord
        let compare = (a, b) => a == b ? #equal_to : #greater_than
      }
      module Bad = Verify.Ord(BothGreater)
      module Good = Verify.Ord(Int.Ord)
      to_be((false, true, true), expect((
        Bad.antisymmetry(1, 2),
        Good.antisymmetry(1, 2),
        Good.antisymmetry(2, 1),
      )), ...)
    })

    it("should accept a tie under case-insensitive equality", () => {
      module CaseInsensitive = {
        type t = string
        let compare = (a, b) =>
          String.Ord.compare(Stdlib_String.toLowerCase(a), Stdlib_String.toLowerCase(b))
        let eq = (a, b) => compare(a, b) == #equal_to
      }
      module Ord = Verify.Ord(CaseInsensitive)
      to_be(true, expect(Ord.antisymmetry("A", "a")), ...)
    })

    it("should reject disagreement between comparison and equality", () => {
      module FalseTie = {
        include Int.Ord
        let compare = (_, _) => #equal_to
      }
      module FalseOrder = {
        include Int.Ord
        let eq = (_, _) => true
      }
      module Tie = Verify.Ord(FalseTie)
      module Order = Verify.Ord(FalseOrder)
      to_be((false, false), expect((
        Tie.antisymmetry(1, 2),
        Order.antisymmetry(1, 2),
      )), ...)
    })
  })

  describe("Verify Semiring", () => {
    it("should reject a multiplication with only a left identity", () => {
      module LeftIdentity = {
        include Int.Semiring
        let multiply = (_, b) => b
      }
      module Bad = Verify.Semiring(LeftIdentity)
      module Good = Verify.Semiring(Int.Semiring)
      to_be((false, true), expect((
        Bad.multiplicative_identity(2),
        Good.multiplicative_identity(2),
      )), ...)
    })

    it("should reject a multiplication that fails to absorb zero on either side", () => {
      module BadLeft = {
        include Int.Semiring
        let multiply = (a, b) => a == zero ? b : Int.Semiring.multiply(a, b)
      }
      module BadRight = {
        include Int.Semiring
        let multiply = (a, b) => b == zero ? a : Int.Semiring.multiply(a, b)
      }
      module Left = Verify.Semiring(BadLeft)
      module Right = Verify.Semiring(BadRight)
      module Good = Verify.Semiring(Int.Semiring)
      to_be((false, false, true), expect((
        Left.zero_absorption(2),
        Right.zero_absorption(2),
        Good.zero_absorption(2),
      )), ...)
    })
  })

  describe("Verify Medial Quasigroup", () => {
    it("should distinguish cancellation from mediality", () => {
      module Concatenation = Verify.Medial_Quasigroup(String.Monoid)
      module Addition = Verify.Medial_Quasigroup(Int.Additive.Medial_Quasigroup)
      to_be((true, false, true), expect((
        Concatenation.cancellative("x", "a", "b"),
        Concatenation.bicommutativity("a", "b", "c", "d"),
        Addition.bicommutativity(1, 2, 3, 4),
      )), ...)
    })
  })

  describe("Verify Bounded Lattice", () => {
    it("uses supplied equality for bounded join and meet identity", () => {
      module CanonicalBool = {
        type t = int
        let bottom = 0
        let top = 1
        let join = (a, b) => a != 0 || b != 0 ? 1 : 0
        let meet = (a, b) => a != 0 && b != 0 ? 1 : 0
        let eq = (a, b) => (a != 0) == (b != 0)
      }
      module Bad = {
        include CanonicalBool
        let join = (_, _) => bottom
        let meet = (_, _) => bottom
      }
      module Join = Verify.Compare.Bounded_Join_Semilattice(CanonicalBool, CanonicalBool)
      module Meet = Verify.Compare.Bounded_Meet_Semilattice(CanonicalBool, CanonicalBool)
      module Bad_Join = Verify.Compare.Bounded_Join_Semilattice(Bad, CanonicalBool)
      module Bad_Meet = Verify.Compare.Bounded_Meet_Semilattice(Bad, CanonicalBool)
      to_be(
        (true, true, false, false),
        expect((Join.identity(2), Meet.identity(2), Bad_Join.identity(2), Bad_Meet.identity(2))),
        ...
      )
    })

    it("should use instance equality for noncanonical lattice elements", () => {
      module CanonicalBool = {
        type t = int
        let bottom = 0
        let top = 1
        let join = (a, b) => a != 0 || b != 0 ? 1 : 0
        let meet = (a, b) => a != 0 && b != 0 ? 1 : 0
        let eq = (a, b) => (a != 0) == (b != 0)
      }
      module V = Verify.Compare.Bounded_Lattice(CanonicalBool, CanonicalBool)
      to_be(true, expect(V.absorption(2, 0)), ...)
    })
  })

  describe("Verify Comonad", () => {
    it("should check identity with a plain payload and preserve its context", () => {
      module WithContext = {
        type t<'a> = ('a, int)
        let extract = ((a, _)) => a
        let map = (f, (a, context)) => (f(a), context)
        let extend = (f, ((_, context) as value)) => (f(value), context)
      }
      module DropContext = {
        include WithContext
        let extend = (f, value) => (f(value), 0)
      }
      module Good = Verify.Comonad(WithContext)
      module Bad = Verify.Comonad(DropContext)
      let render = ((a, context)) => Stdlib_Int.toString(a + context)
      to_be((true, false), expect((
        Good.identity_with((a, b) => a == b, render, (2, 3)),
        Bad.identity_with((a, b) => a == b, render, (2, 3)),
      )), ...)
    })
  })

  describe("Verify Applicative", () => {
    it("should reject interchange when apply discards extra functions", () => {
      module FirstFunction = {
        include Array.Applicative
        let apply = (fs, xs) =>
          switch Stdlib_Array.get(fs, 0) {
          | Some(f) => Stdlib_Array.map(xs, f)
          | None => []
          }
      }
      module Bad = Verify.Applicative(FirstFunction)
      module Good = Verify.Applicative(Array.Applicative)
      let increment = x => x + 1
      let double = x => x * 2
      to_be((true, false, true), expect((
        Bad.interchange([increment], 3),
        Bad.interchange([increment, double], 3),
        Good.interchange([increment, double], 3),
      )), ...)
    })
  })

  describe("Verify Alternative", () => {
    it("detects distributivity failures hidden by singleton function contexts", () => {
      module DropLaterFunctions = {
        include List.Alternative
        let apply = (fs, values) => {
          let first_two = switch fs {
          | list{f, g, ..._} => list{f, g}
          | _ => fs
          }
          List.Alternative.apply(first_two, values)
        }
      }
      module Bad = Verify.Alternative(DropLaterFunctions)
      module Good = Verify.Alternative(List.Alternative)
      let increment = n => n + 1
      let double = n => n * 2
      let decrement = n => n - 1
      to_be(
        (true, false, true),
        expect((
          Bad.distributivity(list{increment}, list{double}, list{3}),
          Bad.distributivity(list{increment, double}, list{decrement}, list{3}),
          Good.distributivity(list{increment, double}, list{decrement}, list{3}),
        )),
        ...
      )
    })

    it("should reject an empty function context that returns the argument's error", () => {
      module Alt = Result.Alt(StringType)
      module ConflictingErrors = {
        include ResultStringApplicative
        let alt = Alt.alt
        let empty = Error("empty")
        let apply = (f, x) =>
          switch (f, x) {
          | (Error(_), Error(e)) => Error(e)
          | _ => ResultStringApplicative.apply(f, x)
          }
      }
      module Bad = Verify.Alternative(ConflictingErrors)
      module Good = Verify.Alternative(Option.Alternative)
      to_be((true, false, true), expect((
        Bad.annihalation(Ok(x => x + 1)),
        Bad.annihilation(Error("other"): result<int, string>),
        Good.annihilation(Some(2)),
      )), ...)
    })
  })

  describe("Verify Ring", () => {
    it("should reject an additive inverse that works in only one operand order", () => {
      module OneSided = {
        include Int.Ring
        let add = (a, b) => a == 2 && b == -2 ? 1 : Int.Ring.add(a, b)
      }
      module Bad = Verify.Ring(OneSided)
      module Good = Verify.Ring(Int.Ring)
      to_be((false, false, true), expect((
        Bad.additive_inverse(2),
        Bad.additive_inverse(-2),
        Good.additive_inverse(2),
      )), ...)
    })
  })

  describe("Verify reciprocal laws", () => {
    it("should reject a Field whose reciprocal is always zero", () => {
      module ZeroReciprocal = {
        include Float.Field
        let reciprocal = _ => zero
      }
      module Bad = Verify.Field(ZeroReciprocal)
      module Good = Verify.Field(Float.Field)
      to_be((false, false, true), expect((
        Bad.non_zero_multiplicative_inverse(2.0, 0.0),
        Bad.non_zero_multiplicative_inverse(0.0, 4.0),
        Good.non_zero_multiplicative_inverse(2.0, 4.0),
      )), ...)
    })

    it("should not require a reciprocal at zero under the supplied equality", () => {
      module NormalizeZero = {
        type t = float
        let normalize = a => a == -99.0 ? 0.0 : a
        let eq = (a, b) => normalize(a) == normalize(b)
      }
      module PartialReciprocal = {
        include Float.Field
        let reciprocal = a => NormalizeZero.eq(a, zero) ? zero : Float.Field.reciprocal(a)
      }
      module DivisionRing = Verify.Compare.Division_Ring(PartialReciprocal, NormalizeZero)
      module Field = Verify.Compare.Field(PartialReciprocal, NormalizeZero)
      to_be((true, true, true, true), expect((
        DivisionRing.multiplicative_inverse(0.0),
        DivisionRing.multiplicative_inverse(-99.0),
        Field.non_zero_multiplicative_inverse(-99.0, 0.0),
        Field.non_zero_multiplicative_inverse(0.0, -99.0),
      )), ...)
    })
  })

  describe("Verify Euclidean laws", () => {
    it("should use the supplied equality to exclude zero operands", () => {
      module NormalizeZero = {
        type t = int
        let normalize = a => a == -99 ? 0 : a
        let eq = (a, b) => normalize(a) == normalize(b)
      }
      module AlternateZero = {
        include Int.Euclidean_Ring
        let multiply = (a, b) => NormalizeZero.normalize(a) * NormalizeZero.normalize(b)
        let modulo = (a, b) =>
          NormalizeZero.eq(b, zero) ? zero : Int.Euclidean_Ring.modulo(a, b)
      }
      module V = Verify.Compare.Euclidean_Ring(AlternateZero, NormalizeZero)
      to_be((true, true, true, true, true), expect((
        V.integral_domain(2, -99),
        V.integral_domain(-99, 2),
        V.remainder(5, -99),
        V.submultiplicative(2, -99),
        V.submultiplicative(-99, 2),
      )), ...)
    })

    it("should check degree monotonicity only for nonzero factors", () => {
      module InvalidDegree = {
        include Int.Euclidean_Ring
        let degree = a => a == 2 ? 2 : 0
      }
      module ZeroProduct = {
        include Int.Euclidean_Ring
        let multiply = (_, _) => zero
        let degree = a => a == zero ? 10 : Int.Euclidean_Ring.degree(a)
      }
      module Good = Verify.Euclidean_Ring(Int.Euclidean_Ring)
      module Bad = Verify.Euclidean_Ring(InvalidDegree)
      module Zero = Verify.Euclidean_Ring(ZeroProduct)
      to_be((true, true, true, false, false), expect((
        Good.submultiplicative(2, 0),
        Good.submultiplicative(0, 2),
        Good.submultiplicative(2, 3),
        Bad.submultiplicative(2, 3),
        Zero.submultiplicative(2, 3),
      )), ...)
    })
  })

  describe("Array", () => {
    it("should zip_with to the shorter input", () =>
      to_be([11, 22], expect(Array.zip_with((a, b) => a + b, [1, 2, 3], [10, 20])), ...)
    )

    it("should preserve empty zip output", () =>
      to_be([], expect(Array.zip([], [1, 2])), ...)
    )
  })

  describe("Dict", () => {
    it("should keep left dict values on key collisions", () =>
      to_be(1, expect(Dict.merge(
        Stdlib_Dict.fromArray(Stdlib_List.toArray(list{("x", 1)})),
        Stdlib_Dict.fromArray(Stdlib_List.toArray(list{("x", 2)})),
      )->Stdlib_Dict.get("x")->Stdlib_Option.getOrThrow), ...)
    )

    it("should mutate and return the inserted dict", () => {
      let dict = Stdlib_Dict.make()
      let output = Dict.insert("x", 2, dict)
      to_be((true, Some(2)), expect((output === dict, Stdlib_Dict.get(dict, "x"))), ...)
    })
  })

  describe("Option", () => {
    it("should preserve maybe argument order", () => {
      let render = Option.maybe(~f=x => Stdlib_Int.toString(x), ~default="none", ...)
      to_be(("none", "42"), expect((render(None), render(Some(42)))), ...)
    })
  })

  describe("Result", () => {
    it("should preserve result eliminator branch order", () => {
      let render = Result.result(x => "ok:" ++ Stdlib_Int.toString(x), x => "error:" ++ x, ...)
      to_be(("ok:42", "error:bad"), expect((render(Ok(42)), render(Error("bad")))), ...)
    })

    it("should preserve Error before Ok ordering", () =>
      to_be(#less_than, expect(ResultIntStringOrd.compare(Error("a"), Ok(1))), ...)
    )
  })

  describe("Tuple", () => {
    it("should preserve first and second helpers", () =>
      to_be((1, "x"), expect((Tuple.first((1, "x")), Tuple.second((1, "x")))), ...)
    )
  })

  describe("Date", () => {
    it("should compare by epoch milliseconds", () =>
      to_be(#less_than, expect(Date.Ord.compare(Stdlib_Date.fromTime(1.0), Stdlib_Date.fromTime(2.0))), ...)
    )
  })

  describe("Float", () => {
    it("should use ReScript-native JS float show formatting", () =>
      to_be(
        ("0", "1", "1.5", "0.00001", "1000000000000", "NaN", "Infinity"),
        expect((
          Float.Show.show(0.0),
          Float.Show.show(1.0),
          Float.Show.show(1.5),
          Float.Show.show(0.00001),
          Float.Show.show(1.0e12),
          Float.Show.show(0.0 /. 0.0),
          Float.Show.show(1.0 /. 0.0),
        )),
        ...
      )
    )
  })
})
