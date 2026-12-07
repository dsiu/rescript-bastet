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

  let fold_left: (('a, 'b) => 'a, 'a, list<'b>) => 'a = (f, init, xs) => List.reduce(xs, init, f)

  and fold_right: (('a, 'b) => 'b, 'b, list<'a>) => 'b = (f, init, xs) =>
    xs->List.toArray->Array.reduceRight(init, (acc, x) => f(x, acc))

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

  let cons = y => ys => list{y, ...ys}
  let cons4 = a => b => c => d => ys => list{a, b, c, d, ...ys}
  let singleton = y => list{y}

  let traverse = (f, xs: t<'a>) => {
    let rec go = (acc, ys) =>
      switch ys {
      | list{d, c, b, a, ...tl} =>
        let fd = f(d)
        let fc = f(c)
        let fb = f(b)
        let fa = f(a)
        let batch = A.apply(A.apply(A.apply(A.map(cons4, fa), fb), fc), fd)
        go(A.apply(batch, acc), tl)
      | list{x, ...tl} => go(A.apply(A.map(cons, f(x)), acc), tl)
      | list{} => acc
      }
    switch List.reverse(xs) {
    | list{} => A.pure(list{})
    | list{last, ...rest} => go(A.map(singleton, f(last)), rest)
    }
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

  let show = xs => "[" ++ (M.intercalate_map(~separator=", ", S.show, xs) ++ "]")
}

module Infix = {
  include Bastet_Infix.Monad(Monad)
  include Bastet_Infix.Alternative(Alternative)
}
