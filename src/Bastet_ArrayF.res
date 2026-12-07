open Bastet_Interface
module Interface = Bastet_Interface
module Default = Bastet_Default
module Infix = Bastet_Infix
module Functions = Bastet_Functions
module String = Bastet_String

module type IMPL = {
  let length: array<'a> => int

  let make: (int, 'a) => array<'a>

  let append: (array<'a>, array<'a>) => array<'a>

  let map: ('a => 'b, array<'a>) => array<'b>

  let mapi: (('a, int) => 'b, array<'a>) => array<'b>

  let fold_left: (('a, 'b) => 'a, 'a, array<'b>) => 'a

  let every: ('a => bool, array<'a>) => bool

  let slice: (~start: int, ~end_: int, array<'a>) => array<'a>
}

module type ARRAY = {
  let zip_with: (('a, 'b) => 'c, array<'a>, array<'b>) => array<'c>

  let zip: (array<'a>, array<'b>) => array<('a, 'b)>

  module type EQ_F = (E: Interface.EQ) =>
  {
    type t = array<E.t>

    let eq: (t, t) => bool
  }

  module type ORD_F = (O: Interface.ORD) =>
  {
    type t = array<O.t>

    let eq: (t, t) => bool

    let compare: (t, t) => Interface.ordering
  }

  module type SHOW_F = (S: Interface.SHOW) =>
  {
    type t = array<S.t>

    let show: t => string
  }

  module type TRAVERSABLE_F = (A: Interface.APPLICATIVE) =>
  {
    type t<'a> = array<'a>

    let map: ('a => 'b, t<'a>) => t<'b>

    let fold_left: (('a, 'b) => 'a, 'a, t<'b>) => 'a

    let fold_right: (('b, 'a) => 'a, 'a, t<'b>) => 'a

    module Fold_Map: (M: Interface.MONOID) =>
    {
      let fold_map: ('a => M.t, t<'a>) => M.t
    }

    module Fold_Map_Any: (M: Interface.MONOID_ANY) =>
    {
      let fold_map: ('a => M.t<'b>, t<'a>) => M.t<'b>
    }

    module Fold_Map_Plus: (P: Interface.PLUS) =>
    {
      let fold_map: ('a => P.t<'b>, t<'a>) => P.t<'b>
    }

    type applicative_t<'a> = A.t<'a>

    let traverse: ('a => applicative_t<'b>, t<'a>) => applicative_t<t<'b>>

    let sequence: t<applicative_t<'a>> => applicative_t<t<'a>>
  }

  module Functor: {
    type t<'a> = array<'a>

    let map: ('a => 'b, t<'a>) => t<'b>
  }

  module Alt: {
    type t<'a> = array<'a>

    let map: ('a => 'b, t<'a>) => t<'b>

    let alt: (t<'a>, t<'a>) => t<'a>
  }

  module Apply: {
    type t<'a> = array<'a>

    let map: ('a => 'b, t<'a>) => t<'b>

    let apply: (t<'a => 'b>, t<'a>) => t<'b>
  }

  module Applicative: {
    type t<'a> = array<'a>

    let map: ('a => 'b, t<'a>) => t<'b>

    let apply: (t<'a => 'b>, t<'a>) => t<'b>

    let pure: 'a => t<'a>
  }

  module Monad: {
    type t<'a> = array<'a>

    let map: ('a => 'b, t<'a>) => t<'b>

    let apply: (t<'a => 'b>, t<'a>) => t<'b>

    let pure: 'a => t<'a>

    let flat_map: (t<'a>, 'a => t<'b>) => t<'b>
  }

  module Foldable: {
    type t<'a> = array<'a>

    let fold_left: (('a, 'b) => 'a, 'a, t<'b>) => 'a

    let fold_right: (('b, 'a) => 'a, 'a, t<'b>) => 'a

    module Fold_Map: (M: Interface.MONOID) =>
    {
      let fold_map: ('a => M.t, t<'a>) => M.t
    }

    module Fold_Map_Any: (M: Interface.MONOID_ANY) =>
    {
      let fold_map: ('a => M.t<'b>, t<'a>) => M.t<'b>
    }

    module Fold_Map_Plus: (P: Interface.PLUS) =>
    {
      let fold_map: ('a => P.t<'b>, t<'a>) => P.t<'b>
    }
  }

  module Unfoldable: {
    type t<'a> = array<'a>

    let unfold: ('a => option<('a, 'a)>, 'a) => t<'a>
  }

  module Traversable: TRAVERSABLE_F

  module Eq: EQ_F

  module Ord: ORD_F

  module Show: SHOW_F

  module Invariant: {
    type t<'a> = array<'a>

    let imap: ('a => 'b, 'b => 'a, t<'a>) => t<'b>
  }

  module Extend: {
    type t<'a> = array<'a>

    let map: ('a => 'b, t<'a>) => t<'b>

    let extend: (t<'a> => 'b, t<'a>) => t<'b>
  }

  module Infix: {
    let \"<$>": ('a => 'b, Monad.t<'a>) => Monad.t<'b>

    let \"<@>": (Monad.t<'a>, 'a => 'b) => Monad.t<'b>

    let \"<*>": (Monad.t<'a => 'b>, Monad.t<'a>) => Monad.t<'b>

    let \">>=": (Monad.t<'a>, 'a => Monad.t<'b>) => Monad.t<'b>

    let \"=<<": ('a => Monad.t<'b>, Monad.t<'a>) => Monad.t<'b>

    let \">=>": ('a => Monad.t<'b>, 'b => Monad.t<'c>, 'a) => Monad.t<'c>

    let \"<=<": ('a => Monad.t<'b>, 'c => Monad.t<'a>, 'c) => Monad.t<'b>

    let \"<<=": (Extend.t<'a> => 'b, Extend.t<'a>) => Extend.t<'b>

    let \"=>>": (Extend.t<'a>, Extend.t<'a> => 'b) => Extend.t<'b>
  }
}

module Make = (A: IMPL): ARRAY => {
  @send external slice_range: (array<'a>, float, float) => array<'a> = "slice"

  type flat_map_state<'b> =
    | Collecting(float)
    | Native(array<'b>)

  let rec concat_chunks = chunks => {
    let batch_size = 1024
    let count = Array.length(chunks)
    if count <= batch_size {
      Array.concatMany([], chunks)
    } else {
      let batch_size_f = Int.toFloat(batch_size)
      let count_f = Int.toFloat(count)
      let batch_count = Math.ceil(count_f /. batch_size_f)->Float.toInt
      let batches = Array.fromInitializer(~length=batch_count, i => {
        let start = Int.toFloat(i) *. batch_size_f
        let end = Math.min(count_f, start +. batch_size_f)
        Array.concatMany([], slice_range(chunks, start, end))
      })
      concat_chunks(batches)
    }
  }

  let max_array_length = 4294967295.0

  let flat_map = (xs, f) =>
    if Array.length(xs) <= 2 {
      Array.reduce(xs, [], (result, x) => Array.concat(result, f(x)))
    } else {
      let chunks = []
      let state = Array.reduce(xs, Collecting(0.0), (state, x) =>
        switch state {
        | Native(result) => Native(Array.concat(result, f(x)))
        | Collecting(length) =>
          let chunk = Array.concat([], f(x))
          let chunk_length = Array.length(chunk)
          let length = length +. Int.toFloat(chunk_length)
          if length > max_array_length {
            Native(Array.concat(concat_chunks(chunks), chunk))
          } else {
            if chunk_length != 0 {
              Array.push(chunks, chunk)
            }
            Collecting(length)
          }
        }
      )
      switch state {
      | Native(result) => result
      | Collecting(_) => concat_chunks(chunks)
      }
    }
  let get_checked = (xs, i) => {
    if i < 0 || i >= Array.length(xs) {
      throw(Invalid_argument("index out of bounds"))
    } else {
      Array.getUnsafe(xs, i)
    }
  }

  let zip_with: (('a, 'b) => 'c, array<'a>, array<'b>) => array<'c> = (f, xs, ys) => {
    let l = A.length(xs) < A.length(ys) ? A.length(xs) : A.length(ys)
    and index = ref(0)
    and result = ref(None)
    for i in 0 to l - 1 {
      let value = f(get_checked(xs, i), get_checked(ys, i))
      switch result.contents {
      | Some(arr) => arr[index.contents] = value
      | None => result := Some(A.make(l, value))
      }
      index := index.contents + 1
    }
    switch result.contents {
    | Some(array) => array
    | None => []
    }
  }

  let zip: (array<'a>, array<'b>) => array<'c> = (xs, ys) => zip_with((a, b) => (a, b), xs, ys)

  module type EQ_F = (E: EQ) => (EQ with type t = array<E.t>)

  module type ORD_F = (O: ORD) => (ORD with type t = array<O.t>)

  module type SHOW_F = (S: SHOW) => (SHOW with type t = array<S.t>)

  module type TRAVERSABLE_F = (A: APPLICATIVE) =>
  (TRAVERSABLE with type t<'a> = array<'a> and type applicative_t<'a> = A.t<'a>)

  module Functor: FUNCTOR with type t<'a> = array<'a> = {
    type t<'a> = array<'a>

    let map = A.map
  }

  module Alt: ALT with type t<'a> = array<'a> = {
    include Functor

    let alt = A.append
  }

  module Apply: APPLY with type t<'a> = array<'a> = {
    include Functor

    let apply = (fn_array, a) => flat_map(fn_array, f => map(f, a))
  }

  module Applicative: APPLICATIVE with type t<'a> = array<'a> = {
    include Apply

    let pure = a => [a]
  }

  module Monad: MONAD with type t<'a> = array<'a> = {
    include Applicative

    let flat_map = flat_map
  }

  module Foldable: FOLDABLE with type t<'a> = array<'a> = {
    type t<'a> = array<'a>

    let fold_left = A.fold_left

    and fold_right: (('b, 'a) => 'a, 'a, t<'b>) => 'a = (f, init, xs) =>
      Array.reduceRight(xs, init, (x, y) => f(y, x))

    module Fold_Map = (M: MONOID) => {
      module D = Default.Fold_Map(
        M,
        {
          type t<'a> = array<'a>

          //          let (fold_left, fold_right) = (fold_left, fold_right)
          let fold_left = fold_left
          let fold_right = fold_right
        },
      )

      let fold_map = D.fold_map_default_left
    }

    module Fold_Map_Any = (M: MONOID_ANY) => {
      module D = Default.Fold_Map_Any(
        M,
        {
          type t<'a> = array<'a>

          let (fold_left, fold_right) = (fold_left, fold_right)
        },
      )

      let fold_map = D.fold_map_default_left
    }

    module Fold_Map_Plus = (P: PLUS) => {
      module D = Default.Fold_Map_Plus(
        P,
        {
          type t<'a> = array<'a>

          let (fold_left, fold_right) = (fold_left, fold_right)
        },
      )

      let fold_map = D.fold_map_default_right
    }
  }

  module Unfoldable: UNFOLDABLE with type t<'a> = array<'a> = {
    type t<'a> = array<'a>

    let unfold = (f, init) => {
      let rec loop = (acc, seed) =>
        switch f(seed) {
        | Some(a, next) => loop(list{a, ...acc}, next)
        | None => acc->List.toArray->Array.toReversed
        }
      loop(list{}, init)
    }
  }

  module Traversable: TRAVERSABLE_F = (A: APPLICATIVE) => {
    type rec t<'a> = array<'a>

    and applicative_t<'a> = A.t<'a>

    include (Functor: FUNCTOR with type t<'a> := t<'a>)

    include (Foldable: FOLDABLE with type t<'a> := t<'a>)

    module I = Infix.Apply(A)

    let prepend = x => suffix => list{x, ...suffix}
    let finish = x => suffix => List.toArray(list{x, ...suffix})

    let apply2 = (fn, fx, acc) => {
      open I
      \"<*>"(\"<*>"(A.pure(fn), fx), acc)
    }

    let traverse = (f, xs: array<'a>) => {
      let pending = Array.reduceRight(xs, None, (pending, x) => {
        let fx = f(x)
        switch pending {
        | None => Some(fx, A.pure(list{}))
        | Some(prev_fx, suffixes) => Some(fx, apply2(prepend, prev_fx, suffixes))
        }
      })
      switch pending {
      | None => A.pure([])
      | Some(last_fx, suffixes) => apply2(finish, last_fx, suffixes)
      }
    }

    module D = Default.Sequence({
      type rec t<'a> = array<'a>

      and applicative_t<'a> = A.t<'a>

      let traverse = traverse
    })

    let sequence = D.sequence_default
  }

  // JS array indices can exceed ReScript's signed 32-bit int range.
  @get_index external get_at: (array<'a>, float) => 'a = ""

  module Eq: EQ_F = (E: EQ) => {
    type t = array<E.t>

    let eq = (xs, ys) => {
      let length = A.length(xs)
      let end_index = Int.toFloat(length)
      let rec equal_from = i =>
        i >= end_index || (E.eq(get_at(xs, i), get_at(ys, i)) && equal_from(i +. 1.0))
      length == A.length(ys) && equal_from(0.0)
    }
  }

  module Ord: ORD_F = (O: ORD) => {
    include Eq(O)

    let compare = (xs, ys) =>
      switch (A.length(xs), A.length(ys)) {
      | (lx, ly) if lx < ly => #less_than
      | (lx, ly) if lx > ly => #greater_than
      | (length, _) =>
        let end_index = Int.toFloat(length)
        let rec compare_from = i =>
          switch i >= end_index {
          | true => #equal_to
          | false =>
            switch O.compare(get_at(xs, i), get_at(ys, i)) {
            | #equal_to => compare_from(i +. 1.0)
            | ordering => ordering
            }
          }
        compare_from(0.0)
      }
  }

  module Show: SHOW_F = (S: SHOW) => {
    module F = Functions.Foldable(Foldable)
    module M = F.Monoid(String.Monoid)

    type t = array<S.t>

    let show = xs => "[" ++ (M.intercalate_map(~separator=", ", S.show, xs) ++ "]")
  }

  module Invariant: INVARIANT with type t<'a> = array<'a> = {
    type t<'a> = array<'a>

    //    let imap = (. f, _) => Functor.map(f)
    let imap: ('a => 'b, 'b => 'a, t<'a>) => t<'b> = (f, _, x) => Functor.map(f, x)
  }

  module Extend: EXTEND with type t<'a> = array<'a> = {
    include Functor

    let extend = (f, xs) => A.mapi((_, i) => f(A.slice(xs, ~start=i, ~end_=A.length(xs))), xs)
  }

  module Infix = {
    include Infix.Monad(Monad)
    include Infix.Extend(Extend)
  }
}
