open Bastet_Interface

// For pre-instantiated effects whose final map does not add an async turn.
module Make: Bastet_Array.TRAVERSABLE_F = (Effect: APPLICATIVE) => {
  type t<'a> = array<'a>
  type applicative_t<'a> = Effect.t<'a>

  include (Bastet_Array.Functor: FUNCTOR with type t<'a> := t<'a>)
  include (Bastet_Array.Foldable: FOLDABLE with type t<'a> := t<'a>)

  let traverse = (f, xs) => {
    let prepend = x => suffix => list{x, ...suffix}
    let branches = Array.reduceRight(xs, Effect.pure(list{}), (suffixes, x) => {
      let prepend_each = Effect.apply(Effect.pure(prepend), f(x))
      Effect.apply(prepend_each, suffixes)
    })
    Effect.map(List.toArray, branches)
  }

  module Sequence = Bastet_Default.Sequence({
    type t<'a> = array<'a>
    type applicative_t<'a> = Effect.t<'a>
    let traverse = traverse
  })

  let sequence = Sequence.sequence_default
}
