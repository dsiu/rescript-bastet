open Bastet_Interface
module Function = Bastet_Function
module Default = Bastet_Default
module Infix = Bastet_Infix

let \"<." = Function.Infix.\"<."

let fold_left_keys = (f, initial, dict) =>
  dict
  ->Dict.keysToArray
  ->Array.reduce(initial, (acc, key) => f(acc, key, Dict.getUnsafe(dict, key)))

let fold_left = (f, initial, dict) =>
  fold_left_keys((acc, _, value) => f(acc, value), initial, dict)

external unsafe_from_object: 'a => dict<'b> = "%identity"

let insert: (string, 'a, dict<'a>) => dict<'a> = (key, value, dict) => {
  Dict.set(dict, key, value)
  dict
}

let merge = (left, right) => {
  let add = (dict, key, value) => insert(key, value, dict)
  let result = fold_left_keys(add, Dict.make(), right)
  fold_left_keys(add, result, left)
}

module type TRAVERSABLE_F = (A: APPLICATIVE) =>
(TRAVERSABLE with type t<'a> = dict<'a> and type applicative_t<'a> = A.t<'a>)

module Functor: FUNCTOR with type t<'a> = dict<'a> = {
  type t<'a> = dict<'a>

  let map = (f, a) => {
    let result = Dict.make()
    a->Dict.keysToArray->Array.forEach(key => {
      Dict.set(result, key, f(Dict.getUnsafe(a, key)))
    })
    result
  }
}

module Apply: APPLY with type t<'a> = dict<'a> = {
  include Functor

  let apply = (functions, values) => {
    let copy_keys = (target, source, keys) =>
      keys->Array.forEach(key => Dict.set(target, key, Dict.getUnsafe(source, key)))

    let (result, _) = fold_left(((acc, keys), f) => {
      let mapped = map(f, values)
      let mapped_keys = Dict.keysToArray(mapped)
      // With the same keys in the same order, every mapped value loses to the accumulator.
      if Array.equal(keys, mapped_keys, (a, b) => a == b) {
        (acc, keys)
      } else {
        let merged = Dict.make()
        copy_keys(merged, mapped, mapped_keys)
        copy_keys(merged, acc, keys)
        (merged, Dict.keysToArray(merged))
      }
    }, (Dict.make(), []), functions)
    result
  }
}

module Alt: ALT with type t<'a> = dict<'a> = {
  include Functor

  let alt = merge
}

module Plus: PLUS with type t<'a> = dict<'a> = {
  include Alt

  let empty = Obj.magic(Dict.make())
}

module Foldable: FOLDABLE with type t<'a> = dict<'a> = {
  type t<'a> = dict<'a>

  let fold_left = fold_left

  and fold_right: (('b, 'a) => 'a, 'a, t<'b>) => 'a = (f, init, a) =>
    Array.reduceRight(Dict.valuesToArray(a), init, (x, y) => f(y, x))

  module Fold_Map = (M: MONOID) => {
    module D = Default.Fold_Map(
      M,
      {
        type t<'a> = dict<'a>

        let (fold_left, fold_right) = (fold_left, fold_right)
      },
    )

    let fold_map = D.fold_map_default_left
  }

  module Fold_Map_Any = (M: MONOID_ANY) => {
    module D = Default.Fold_Map_Any(
      M,
      {
        type t<'a> = dict<'a>

        let (fold_left, fold_right) = (fold_left, fold_right)
      },
    )

    let fold_map = D.fold_map_default_left
  }

  module Fold_Map_Plus = (P: PLUS) => {
    module D = Default.Fold_Map_Plus(
      P,
      {
        type t<'a> = dict<'a>

        let (fold_left, fold_right) = (fold_left, fold_right)
      },
    )

    let fold_map = D.fold_map_default_left
  }
}

module Traversable: TRAVERSABLE_F = (A: APPLICATIVE) => {
  type rec t<'a> = dict<'a>

  and applicative_t<'a> = A.t<'a>

  include (Functor: FUNCTOR with type t<'a> := t<'a>)

  include (Foldable: FOLDABLE with type t<'a> := t<'a>)

  module I = Infix.Apply(A)

  let traverse_with_index = (f, a) => {
    open I
    let branches = fold_left_keys(
      (acc, k, v) => \"<*>"(\"<$>"(entries => value => list{(k, value), ...entries}, acc), f(k, v)),
      A.pure(list{}),
      a,
    )
    A.map(
      entries => List.reduceReverse(entries, Dict.make(), (dict, (k, v)) => insert(k, v, dict)),
      branches,
    )
  }

  //  let traverse = Obj.magic(\"<."(traverse_with_index, Function.const))
  let traverse = Obj.magic((f, ta) => traverse_with_index((_, a) => f(a), ta))

  module D = Default.Sequence({
    type rec t<'a> = dict<'a>

    and applicative_t<'a> = A.t<'a>

    let traverse = traverse
  })

  let sequence = D.sequence_default
}
