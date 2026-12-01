@set external set_length: (array<'a>, int) => unit = "length"
@val external own_keys: array<'a> => array<string> = "Object.keys"
@val external index_of_key: string => int = "Number"

module A = Bastet_ArrayF.MakeWithFlatMap({
  let length = Array.length

  let make = (length, init) => Array.make(~length, init)

  let append = Array.concat

  let map: ('a => 'b, array<'a>) => array<'b> = (fn, array) => Array.map(array, fn)

  let mapi: (('a, int) => 'b, array<'a>) => array<'b> = (fn, array) => Array.mapWithIndex(array, fn)

  let fold_left: (('a, 'b) => 'a, 'a, array<'b>) => 'a = (fn, init, xs) =>
    Array.reduce(xs, init, fn)

  let flat_map = (xs, f) =>
    Array.reduce(xs, [], (result, x) => {
      let chunk = Array.concat([], f(x))
      let offset = Array.length(result)
      let chunk_length = Array.length(chunk)
      if offset == 0 {
        chunk
      } else if Int.toFloat(offset) +. Int.toFloat(chunk_length) > Int.toFloat(max_int) {
        Array.concat(result, chunk)
      } else {
        if chunk_length <= 4096 {
          Array.forEachWithIndex(chunk, (value, index) => {
            Array.setUnsafe(result, offset + index, value)
          })
        } else {
          // Concat creates a fresh chunk whose enumerable own keys are array indices.
          Array.forEach(own_keys(chunk), key => {
            let index = index_of_key(key)
            Array.setUnsafe(result, offset + index, Array.getUnsafe(chunk, index))
          })
        }
        let length = offset + chunk_length
        if Array.length(result) < length {
          set_length(result, length)
        }
        result
      }
    })

  let every: ('a => bool, array<'a>) => bool = (predicate, array) => Array.every(array, predicate)

  let slice: (~start: int, ~end_: int, array<'a>) => array<'a> = (~start, ~end_, array) =>
    Array.slice(array, ~start, ~end=end_)
})

include A
