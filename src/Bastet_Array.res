module A = Bastet_ArrayF.MakeWithFlatMap({
  let length = Array.length

  let make = (length, init) => Array.make(~length, init)

  let append = Array.concat

  let map: ('a => 'b, array<'a>) => array<'b> = (fn, array) => Array.map(array, fn)

  let mapi: (('a, int) => 'b, array<'a>) => array<'b> = (fn, array) => Array.mapWithIndex(array, fn)

  let fold_left: (('a, 'b) => 'a, 'a, array<'b>) => 'a = (fn, init, xs) =>
    Array.reduce(xs, init, fn)

  let rec concat_chunks = chunks => {
    let batch_size = 1024
    let count = Array.length(chunks)
    if count <= batch_size {
      Array.concatMany([], chunks)
    } else {
      // Bound the variadic call without copying the growing output prefix.
      let batches = Array.fromInitializer(~length=(count - 1) / batch_size + 1, i => {
        let start = i * batch_size
        let end = start + min(batch_size, count - start)
        Array.concatMany([], Array.slice(chunks, ~start, ~end))
      })
      concat_chunks(batches)
    }
  }

  let flat_map = (xs, f) => {
    if Array.length(xs) <= 2 {
      Array.reduce(xs, [], (result, x) => Array.concat(result, f(x)))
    } else {
      let chunks = []
      let native_result = ref(None)
      Array.reduce(xs, 0.0, (length, x) => {
        switch native_result.contents {
        | Some(result) =>
          native_result := Some(Array.concat(result, f(x)))
          length
        | None =>
          // Snapshot each callback result before the next callback can change it.
          let chunk = Array.concat([], f(x))
          let chunk_length = Array.length(chunk)
          let length = length +. Int.toFloat(chunk_length)
          if length > 4294967295.0 {
            // Let native concat handle the array length limit at this callback.
            native_result := Some(Array.concat(concat_chunks(chunks), chunk))
          } else if chunk_length != 0 {
            Array.push(chunks, chunk)
          }
          length
        }
      })->ignore
      switch native_result.contents {
      | Some(result) => result
      | None => concat_chunks(chunks)
      }
    }
  }

  let every: ('a => bool, array<'a>) => bool = (predicate, array) => Array.every(array, predicate)

  let slice: (~start: int, ~end_: int, array<'a>) => array<'a> = (~start, ~end_, array) =>
    Array.slice(array, ~start, ~end=end_)
})

include (A: Bastet_ArrayF.ARRAY with module Traversable := A.Traversable)

module Traversable: TRAVERSABLE_F = (Effect: Bastet_Interface.APPLICATIVE) => {
  type t<'a> = array<'a>
  type applicative_t<'a> = Effect.t<'a>

  include (Functor: Bastet_Interface.FUNCTOR with type t<'a> := t<'a>)
  include (Foldable: Bastet_Interface.FOLDABLE with type t<'a> := t<'a>)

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
