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

// Preserve "__proto__" as an own data property on plain `{}` dicts instead of
// invoking Object.prototype.__proto__ via `Dict.set` (`dict[key] = value`).
// Scoping the `Object.defineProperty` external in a local module keeps it
// unexported without `%%private` and compiles away completely.
let insert: (string, 'a, dict<'a>) => dict<'a> = (key, value, dict) => {
  if key == "__proto__" {
    module P = {
      @val
      external define_property: (
        dict<'a>,
        string,
        {"value": 'a, "writable": bool, "enumerable": bool, "configurable": bool},
      ) => unit = "Object.defineProperty"
    }
    P.define_property(
      dict,
      key,
      {
        "value": value,
        "writable": true,
        "enumerable": true,
        "configurable": true,
      },
    )
  } else {
    Dict.set(dict, key, value)
  }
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

  let map = (f, a) =>
    fold_left_keys((acc, key, value) => insert(key, f(value), acc), Dict.make(), a)
}

module Apply: APPLY with type t<'a> = dict<'a> = {
  include Functor

  let apply = (fn_array, a) =>
    fold_left((acc, f) => merge(acc, map(f, a)), Dict.make(), fn_array)
}

module Alt: ALT with type t<'a> = dict<'a> = {
  include Functor

  let alt = merge
}

module Plus: PLUS with type t<'a> = dict<'a> = {
  include Alt

  let empty = Obj.magic(Object.freeze(Object.make()))
}

module Foldable: FOLDABLE with type t<'a> = dict<'a> = {
  type t<'a> = dict<'a>

  let fold_left = fold_left

  and fold_right: (('b, 'a) => 'a, 'a, t<'b>) => 'a = (f, init, a) =>
    a
    ->Dict.keysToArray
    ->Array.reduceRight(init, (acc, key) => f(Dict.getUnsafe(a, key), acc))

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

    let fold_map = D.fold_map_default_right
  }
}

module Traversable: TRAVERSABLE_F = (A: APPLICATIVE) => {
  type rec t<'a> = dict<'a>

  and applicative_t<'a> = A.t<'a>

  include (Functor: FUNCTOR with type t<'a> := t<'a>)

  include (Foldable: FOLDABLE with type t<'a> := t<'a>)

  let cons = y => ys => list{y, ...ys}
  let singleton = y => list{y}

  let build_dict = (keys, values) => {
    let dict = Dict.make()
    let rec fill = (i, ys) =>
      switch ys {
      | list{} => dict
      | list{v, ...tl} =>
        let _ = insert(Array.getUnsafe(keys, i), v, dict)
        fill(i + 1, tl)
      }
    fill(0, values)
  }

  let traverse = (f, a) => {
    let keys = Dict.keysToArray(a)
    let rev_fxs = Array.reduce(keys, list{}, (acc, key) =>
      list{f(Dict.getUnsafe(a, key)), ...acc}
    )
    switch rev_fxs {
    | list{} => A.map(_ => Dict.make(), A.pure())
    | list{last, ...rest} =>
      let branches = List.reduce(rest, A.map(singleton, last), (acc, fx) =>
        A.apply(A.map(cons, fx), acc)
      )
      A.map(values => build_dict(keys, values), branches)
    }
  }

  module D = Default.Sequence({
    type rec t<'a> = dict<'a>

    and applicative_t<'a> = A.t<'a>

    let traverse = traverse
  })

  let sequence = D.sequence_default
}
