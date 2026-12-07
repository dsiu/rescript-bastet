open Bastet_Interface

module type EQ_F = (E: EQ) => (EQ with type t = list<E.t>)

module type SHOW_F = (S: SHOW) => (SHOW with type t = list<S.t>)

module type TRAVERSABLE_F = (A: APPLICATIVE) =>
(TRAVERSABLE with type t<'a> = list<'a> and type applicative_t<'a> = A.t<'a>)

let flat_map = (xs, f) => List.flat(List.map(xs, f))

module Functor: FUNCTOR with type t<'a> = list<'a> = {
  type t<'a> = list<'a>

  let map: ('a => 'b, list<'a>) => list<'b> = (f, xs) => List.map(xs, f)
}

module Alt: ALT with type t<'a> = list<'a> = {
  include Functor

  let alt = (a, b) => List.concat(a, b)
}

module Apply: APPLY with type t<'a> = list<'a> = {
  include Functor

  let apply = (fns, xs) => flat_map(fns, f => map(f, xs))
}

module Applicative: APPLICATIVE with type t<'a> = list<'a> = {
  include Apply

  let pure = a => list{a}
}

module Monad: MONAD with type t<'a> = list<'a> = {
  include Applicative

  let flat_map = flat_map
}

module Plus: PLUS with type t<'a> = list<'a> = {
  include Alt

  let empty = list{}
}

module Alternative: ALTERNATIVE with type t<'a> = list<'a> = {
  include Applicative

  include (Plus: PLUS with type t<'a> := t<'a>)
}

module Foldable: FOLDABLE with type t<'a> = list<'a> = {
  type t<'a> = list<'a>

  let fold_left: (('a, 'b) => 'a, 'a, list<'b>) => 'a = (f, init, xs) =>
    List.reduce(xs, init, (a, b) => f(a, b))

  and fold_right: (('a, 'b) => 'b, 'b, list<'a>) => 'b = (f, init, xs) => {
    let arr = List.toArray(xs)
    let rec loop = (i, acc) =>
      switch i < 0 {
      | true => acc
      | false => loop(i - 1, f(Array.getUnsafe(arr, i), acc))
      }
    loop(Array.length(arr) - 1, init)
  }

  module Fold_Map = (M: MONOID) => {
    module D = Bastet_Default.Fold_Map(
      M,
      {
        type t<'a> = list<'a>

        let fold_left = fold_left
        let fold_right = fold_right
      },
    )

    let fold_map = D.fold_map_default_left
  }

  module Fold_Map_Any = (M: MONOID_ANY) => {
    module D = Bastet_Default.Fold_Map_Any(
      M,
      {
        type t<'a> = list<'a>

        let (fold_left, fold_right) = (fold_left, fold_right)
      },
    )

    let fold_map = D.fold_map_default_left
  }

  module Fold_Map_Plus = (P: PLUS) => {
    module D = Bastet_Default.Fold_Map_Plus(
      P,
      {
        type t<'a> = list<'a>

        let (fold_left, fold_right) = (fold_left, fold_right)
      },
    )

    let fold_map = D.fold_map_default_right
  }
}

module Unfoldable: UNFOLDABLE with type t<'a> = list<'a> = {
  type t<'a> = list<'a>

  let unfold = (f, init) => {
    let rec loop = (acc, seed) =>
      switch f(seed) {
      | Some(a, next) => loop(list{a, ...acc}, next)
      | None => List.reverse(acc)
      }
    loop(list{}, init)
  }
}

module Traversable: TRAVERSABLE_F = (A: APPLICATIVE) => {
  type rec t<'a> = list<'a>

  and applicative_t<'a> = A.t<'a>

  include (Functor: FUNCTOR with type t<'a> := t<'a>)

  include (Foldable: FOLDABLE with type t<'a> := t<'a>)

  module I = Bastet_Infix.Apply(A)

  let traverse = (f, xs: t<'a>) => {
    open I

    List.reduceReverse(xs, A.pure(list{}), (x, acc) => {
      let ff = y => ys => list{y, ...ys}
      let ap = A.pure(ff)
      let ap1 = \"<*>"(ap, f(acc))
      \"<*>"(ap1, x)
    })
  }

  module D = Bastet_Default.Sequence({
    type t<'a> = list<'a>

    type applicative_t<'a> = A.t<'a>

    let traverse = traverse
  })

  let sequence = D.sequence_default
}

module Eq: EQ_F = (E: EQ) => {
  type t = list<E.t>

  let eq = (xs, ys) =>
    List.length(xs) == List.length(ys) && List.equal(xs, ys, E.eq)
}

module Show: SHOW_F = (S: SHOW) => {
  module F = Bastet_Functions.Foldable(Foldable)
  module M = F.Monoid(Bastet_String.Monoid)

  type t = list<S.t>

  let show = xs => "[" ++ (M.intercalate(~separator=", ", Functor.map(S.show, xs)) ++ "]")
}

module Infix = {
  include Bastet_Infix.Monad(Monad)
  include Bastet_Infix.Alternative(Alternative)
}
