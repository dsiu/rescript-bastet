open Bastet_Test_Core

module Array = (
  Arr: Bastet_ArrayF.ARRAY,
  T: TEST,
  Q: QUICKCHECK with type t = T.test,
  A: ARBITRARY with type t = array<int> and type arbitrary<'a> = Q.arbitrary<'a>,
  AA: ARBITRARY_A with type t<'a> = array<'a> and type arbitrary<'a> = Q.arbitrary<'a>,
) => {
  module M = Make(T, Q)
  module Functor = M.Functor(Arr.Functor, AA)
  module Apply = M.Apply(Arr.Applicative, AA)
  module Applicative = M.Applicative(Arr.Applicative, AA)
  module Monad = M.Monad(Arr.Monad, AA)
  module Alt = M.Alt(Arr.Alt, AA)
  module Int_Eq = Arr.Eq(Bastet_Int.Eq)
  module Int_Ord = Arr.Ord(Bastet_Int.Ord)
  module Eq = M.Eq(Int_Eq, A)
  module Ord = M.Ord(Int_Ord, A)
  module Invariant = M.Invariant(Arr.Invariant, AA)

  let zip_with = T.suite(
    "Array.zip_with",
    list{
      T.test("should zip_with two arrays", () =>
        T.check(T.array(T.int), Arr.zip_with(\"*", [1, 2, 3], [4, 5, 6]), [4, 10, 18])
      ),
    },
  )

  let zip = T.suite(
    "Array.zip",
    list{
      T.test("should zip two arrays", () =>
        T.check(
          T.array(T.tuple(T.int, T.string)),
          Arr.zip([1, 2, 3], ["a", "b", "c"]),
          [(1, "a"), (2, "b"), (3, "c")],
        )
      ),
    },
  )

  let foldable = T.suite(
    "Array.Foldable",
    list{
      T.test("should do a left fold", () => {
        T.check(T.int, Arr.Foldable.fold_left(\"+", 0, [1, 2, 3, 4, 5]), 15)
        T.check(T.int, 321, Arr.Foldable.fold_left((acc, x) => acc * 10 + x, 0, [3, 2, 1]))
      }),
      T.test("should do a right fold", () =>
        T.check(T.int, 123, Arr.Foldable.fold_right((x, acc) => acc * 10 + x, 0, [3, 2, 1]))
      ),
      T.test("should do a map fold (int)", () => {
        module F = Arr.Foldable.Fold_Map(Bastet_Int.Additive.Monoid)
        T.check(T.int, F.fold_map(Function.Category.id, [1, 2, 3]), 6)
      }),
      T.test("should do a map fold (list)", () => {
        module F = Arr.Foldable.Fold_Map_Plus(Bastet_List.Plus)
        T.check(
          T.list(T.list(T.int)),
          F.fold_map(Bastet_List.Applicative.pure, [list{1, 2, 3}, list{4, 5}]),
          list{list{1, 2, 3}, list{4, 5}},
        )
      }),
    },
  )

  let unfoldable = T.suite(
    "Array.Unfoldable",
    list{
      T.test("should unfold in steps of one", () => T.check(T.array(T.int), Arr.Unfoldable.unfold(x =>
            if x > 5 {
              None
            } else {
              Some(x, x + 1)
            }
          , 0), [0, 1, 2, 3, 4, 5])),
      T.test("should unfold in steps of five", () => T.check(T.array(T.int), Arr.Unfoldable.unfold(x =>
            if x > 20 {
              None
            } else {
              Some(x, x + 5)
            }
          , 0), [0, 5, 10, 15, 20])),
    },
  )

  let traversable = {
    module V = Arr.Traversable(Bastet_Option.Applicative)
    let traverse = V.traverse
    let sequence = V.sequence

    T.suite(
      "Array.Traversable",
      list{
        T.test("should traverse the array", () => {
          let positive_int = x => x >= 0 ? Some(x) : None

          T.check(T.option(T.array(T.int)), traverse(positive_int, [1, 2, 3]), Some([1, 2, 3]))
          T.check(T.option(T.array(T.int)), traverse(positive_int, [1, 2, -3]), None)
        }),
        T.test("should sequence the array", () => {
          T.check(T.option(T.array(T.int)), sequence([Some(3), Some(4), Some(5)]), Some([3, 4, 5]))
          T.check(T.option(T.array(T.int)), sequence([Some(3), Some(4), None]), None)
        }),
      },
    )
  }

  let show = {
    module S = Arr.Show(Bastet_Int.Show)
    T.suite(
      "Array.Show",
      list{
        T.test("should show the array", () =>
          T.check(T.string, S.show([1, 1, 2, 3, 5, 8, 13]), "[1, 1, 2, 3, 5, 8, 13]")
        ),
      },
    )
  }

  let extend = {
    module V = Verify.Extend(Arr.Extend)
    module Int_Fold = Arr.Foldable.Fold_Map(Bastet_Int.Additive.Monoid)
    module Float_Fold = Arr.Foldable.Fold_Map(Bastet_Float.Additive.Monoid)
    let id = Function.Category.id
    let \"<." = Function.Infix.\"<."
    let fold = Int_Fold.fold_map(id, ...)
    let fold' = Float_Fold.fold_map(id, ...)
    T.suite(
      "Array.Extend",
      list{
        T.test("should extend over each suffix", () =>
          T.check(T.array(T.int), [6, 5, 3], Arr.Extend.extend(fold, [1, 2, 3]))
        ),
        Q.property(
          ~name="should satisfy associativity",
          AA.make_bound(Q.arbitrary_int),
          V.associativity(\"<."(Float.toString(_), fold'), \"<."(Int.toFloat, fold), ...),
        ),
      },
    )
  }

  let comparison = T.suite(
    "Array comparison",
    list{
      Eq.transitivity_with(xs => (xs, Array.copy(xs), Array.copy(xs))),
      T.test("compares elements in arrays of the same length", () =>
        T.check(
          T.tuple(T.bool, T.bool),
          (false, true),
          (Int_Eq.eq([1, 2], [1, 3]), Int_Ord.compare([1, 2], [1, 3]) == #less_than),
        )
      ),
    },
  )

  let alt_order = T.suite(
    "Array.Alt.alt",
    list{
      T.test("should order the arrays correctly", () =>
        T.check(T.array(T.int), Arr.Alt.alt([1, 2, 3], [4, 5]), [1, 2, 3, 4, 5])
      ),
    },
  )

  let suites =
    list{
      Functor.suite,
      Apply.suite,
      Applicative.suite,
      Monad.suite,
      Alt.suite,
      Eq.suite,
      Ord.suite,
      Invariant.suite,
    }
    ->List.map(suite => suite("Array"))
    ->List.concat(list{zip_with, zip, foldable, unfoldable, traversable, show, extend, alt_order, comparison})
}
