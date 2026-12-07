module Stdlib_Array = Array

open! Bastet

open RescriptMocha.Mocha
open BsChai.Expect.Expect
open BsChai.Expect.Combos.End
open BsJsverify.Verify.Arbitrary

/* Bisect.Runtime.write_coverage_data_on_exit () */

module ArbitraryArray: Test.ARBITRARY_A
  with type t<'a> = array<'a>
  and type arbitrary<'a> = arbitrary<'a> = {
  type t<'a> = array<'a>

  type arbitrary<'a> = arbitrary<'a>

  let make = arb_array

  let make_bound = arb_array
}

module ArbitraryArrayInt: Test.ARBITRARY
  with type t = array<int>
  and type arbitrary<'a> = arbitrary<'a> = {
  type t = array<int>

  type arbitrary<'a> = arbitrary<'a>

  let make = arb_array(arb_int(-1000, 1000))
}

module TestArray = Test.Array(
  Bastet.Array,
  MochaI.Test,
  JsVerifyI.Quickcheck,
  ArbitraryArrayInt,
  ArbitraryArray,
)

describe("Array", () => MochaI.run(TestArray.suites))

@val external own_keys: array<'a> => array<string> = "Object.keys"

describe("Array.Eq", () => {
  it("does not read elements past the first mismatch", () => {
    let xs = [1, 2]
    let ys: array<int> = %raw(`Object.defineProperty([9, 2], "1", {
      get() { throw new Error("read past the first mismatch") }
    })`)
    module Eq = Array.Eq(Bastet.Int.Eq)
    to_be(false, expect(Eq.eq(xs, ys)), ...)
  })

  it("compares an in-bounds hole as undefined", () => {
    let xs: array<option<int>> = %raw(`[, 2]`)
    module Eq = Array.Eq({
      type t = option<int>
      let eq = (a, b) => a == b
    })
    to_be((true, false), expect((Eq.eq(xs, [None, Some(2)]), Eq.eq(xs, [Some(1), Some(2)]))), ...)
  })
})

describe("Array.Ord", () => {
  it("does not read elements past the first mismatch", () => {
    let xs: array<int> = %raw(`Object.defineProperty([1, 2], "1", {
      get() { throw new Error("read past the first mismatch") }
    })`)
    let ys: array<int> = %raw(`Object.defineProperty([9, 2], "1", {
      get() { throw new Error("read past the first mismatch") }
    })`)
    module Ord = Array.Ord(Bastet.Int.Ord)
    to_be((#less_than, #greater_than), expect((Ord.compare(xs, ys), Ord.compare(ys, xs))), ...)
  })

  it("compares an in-bounds hole as undefined", () => {
    let xs: array<option<int>> = %raw(`[, 2]`)
    module Ord = Array.Ord(Bastet.Option.Ord(Bastet.Int.Ord))
    to_be(
      (#equal_to, #less_than),
      expect((Ord.compare(xs, [None, Some(2)]), Ord.compare(xs, [Some(1), Some(2)]))),
      ...
    )
  })

  it("orders unequal lengths without reading elements", () => {
    let shorter: array<int> = %raw(`Object.defineProperty([1], "0", {
      get() { throw new Error("read element for unequal lengths") }
    })`)
    let longer: array<int> = %raw(`Object.defineProperty([1, 2], "0", {
      get() { throw new Error("read element for unequal lengths") }
    })`)
    module Ord = Array.Ord(Bastet.Int.Ord)
    to_be(
      (#less_than, #greater_than),
      expect((Ord.compare(shorter, longer), Ord.compare(longer, shorter))),
      ...
    )
  })
})

describe("Array flattening", () => {
  it("preserves order and snapshots reused chunks across batch boundaries", () => {
    let xs = Stdlib_Array.fromInitializer(~length=1100, i => i)
    let chunk = [0]
    let actual = Array.Monad.flat_map(xs, x => {
      Stdlib_Array.setUnsafe(chunk, 0, x)
      chunk
    })
    to_be(xs, expect(actual), ...)
  })

  it("preserves present values and trailing holes in a large later chunk", () => {
    let chunk: array<option<int>> = %raw(`Object.assign([], {
      0: undefined, 65534: 7, label: "ignored", length: 65536
    })`)
    let actual = Array.Monad.flat_map([0, 1, 2], x =>
      switch x {
      | 0 => [Some(5)]
      | 1 => chunk
      | _ => [Some(9)]
      }
    )
    let value_at = i => Stdlib_Array.get(actual, i)->Stdlib.Option.flatMap(x => x)
    to_be(
      (65538, ["0", "1", "65535", "65537"], Some(5), None, Some(7), Some(9)),
      expect((
        Stdlib_Array.length(actual),
        own_keys(actual),
        value_at(0),
        value_at(1),
        value_at(65535),
        value_at(65537),
      )),
      ...
    )
  })

  it("preserves sparse result lengths above the signed 32-bit limit", () => {
    let chunk: array<int> = %raw(`Object.assign([7], {length: 2 ** 31})`)
    let actual = Array.Monad.flat_map([0, 1, 2], x =>
      switch x {
      | 0 => [5]
      | 1 => chunk
      | _ => [9]
      }
    )
    to_be(
      (%raw(`2 ** 31 + 2`), ["0", "1", "2147483649"], Some(5), Some(7)),
      expect((
        Stdlib_Array.length(actual),
        own_keys(actual),
        Stdlib_Array.get(actual, 0),
        Stdlib_Array.get(actual, 1),
      )),
      ...
    )
  })

  it("skips source holes and snapshots each result chunk with its holes intact", () => {
    let xs: array<int> = %raw(`[, 1, 2]`)
    let chunk: array<int> = %raw(`[0, ,]`)
    let calls = []
    let actual = Array.Monad.flat_map(
      xs,
      x => {
        calls->Stdlib_Array.push(x)
        Stdlib_Array.setUnsafe(chunk, 0, x)
        chunk
      },
    )
    let expected: array<int> = %raw(`[1, , 2, ,]`)
    to_be(
      ([1, 2], ["0", "2"], 4, expected),
      expect((calls, own_keys(actual), Stdlib_Array.length(actual), actual)),
      ...
    )
  })

  it("applies functions in function-major order without filling input holes", () => {
    let xs: array<int> = %raw(`[1, , 2, ,]`)
    let calls = []
    let f = (offset, x) => {
      calls->Stdlib_Array.push((offset, x))
      offset + x
    }
    let actual = Array.Apply.apply([f(10, ...), f(20, ...)], xs)
    let expected: array<int> = %raw(`[11, , 12, , 21, , 22, ,]`)
    to_be(
      ([(10, 1), (10, 2), (20, 1), (20, 2)], ["0", "2", "4", "6"], 8, expected),
      expect((calls, own_keys(actual), Stdlib_Array.length(actual), actual)),
      ...
    )
  })

  it("shares batched flat_map across custom ArrayF.Make subclasses", () => {
    module CustomArray = ArrayF.Make({
      let length = Stdlib_Array.length
      let make = (length, init) => Stdlib_Array.make(~length, init)
      let append = Stdlib_Array.concat
      let map = (fn, array) => Stdlib_Array.map(array, fn)
      let mapi = (fn, array) => Stdlib_Array.mapWithIndex(array, fn)
      let fold_left = (fn, init, xs) => Stdlib_Array.reduce(xs, init, fn)
      let every = (predicate, array) => Stdlib_Array.every(array, predicate)
      let slice = (~start, ~end_, array) => Stdlib_Array.slice(array, ~start, ~end=end_)
    })
    let inputs = Stdlib_Array.fromInitializer(~length=2049, i => i)
    let reused = [0]
    let actual = CustomArray.Monad.flat_map(inputs, i => {
      Stdlib_Array.set(reused, 0, i)
      reused
    })
    let applied = CustomArray.Apply.apply([x => x + 1, x => x * 10], [2, 3])
    to_be((inputs, [3, 4, 20, 30]), expect((actual, applied)), ...)
  })
})

describe("Array.Functor.map", () => {
  it("matches ReScript Array.map for holes and explicit undefined values", () => {
    let xs: array<option<int>> = %raw(`[, undefined, 2, ,]`)
    let observe = map => {
      let calls = []
      let result = map(value => {
        calls->Stdlib_Array.push(value)
        switch value {
        | Some(n) => n * 2
        | None => 99
        }
      }, xs)
      (calls, own_keys(result), Stdlib_Array.length(result), result)
    }

    let expected = observe((fn, array) => Stdlib_Array.map(array, fn))
    let actual = observe(Array.Functor.map)
    to_be(expected, expect(actual), ...)
  })
})

describe("Array.traverse", () => {
  module WithOption = Functors.ArrayF.Option.Traversable
  module WithList = Functors.ArrayF.List.Traversable
  module WithPromise = Array.Traversable(Promise.Applicative)

  RescriptMocha.Promise_.it(
    "preserves Promise settlement order for empty, singleton, and multi-element inputs",
    async () => {
      let empty = await Stdlib_Promise.race([
        WithPromise.sequence([]),
        Stdlib_Promise.resolve([99]),
      ])
      let value = Stdlib_Promise.resolve(1)
      let traversal = WithPromise.sequence([value])
      let same_depth = Promise.Apply.apply(
        Promise.Apply.apply(Promise.Applicative.pure(_ => _ => [99]), value),
        Stdlib_Promise.resolve([]),
      )
      let singleton = await Stdlib_Promise.race([traversal, same_depth])
      let first = Stdlib_Promise.resolve(1)
      let second = Stdlib_Promise.resolve(2)
      let pair_traversal = WithPromise.sequence([first, second])
      let pair_depth = Promise.Apply.apply(
        Promise.Apply.apply(Promise.Applicative.pure(_ => _ => [99, 98]), first),
        Promise.Apply.apply(
          Promise.Apply.apply(Promise.Applicative.pure(_ => _ => [98]), second),
          Stdlib_Promise.resolve([]),
        ),
      )
      let pair = await Stdlib_Promise.race([pair_traversal, pair_depth])
      to_be(([], [1], [1, 2]), expect((empty, singleton, pair)), ...)
    },
  )

  it("skips all-hole sparse arrays and earlier indices deleted by a callback", () => {
    let holes: array<int> = %raw(`[, ,]`)
    let hole_calls = []
    let hole_result = WithOption.traverse(x => {
      hole_calls->Stdlib_Array.push(x)
      Some(x)
    }, holes)
    let shrink: array<int> = [1, 2]
    let delete_index: (array<int>, int) => unit = %raw(`(xs, i) => { delete xs[i]; }`)
    let shrink_calls = []
    let shrink_result = WithOption.traverse(x => {
      shrink_calls->Stdlib_Array.push(x)
      if x == 2 {
        delete_index(shrink, 0)
      }
      Some(x)
    }, shrink)
    to_be(
      ([], Some([]), [2], Some([2])),
      expect((hole_calls, hole_result, shrink_calls, shrink_result)),
      ...
    )
  })

  it("reads sparse inputs right to left and sees newly filled indices", () => {
    let xs: array<option<int>> = %raw(`[, undefined, , 3]`)
    let calls = []
    let result = WithOption.traverse(x => {
      calls->Stdlib_Array.push(x)
      if x == Some(3) {
        Stdlib_Array.setUnsafe(xs, 0, Some(1))
      }
      Some(x)
    }, xs)
    to_be(
      ([Some(3), None, Some(1)], Some([Some(1), None, Some(3)]), Some(["0", "1", "2"])),
      expect((calls, result, Stdlib_Option.map(result, own_keys))),
      ...
    )
  })

  it("sequences branches in order and returns independent arrays", () => {
    let result = WithList.sequence([list{1, 2}, list{10, 20}, list{100}])
    let branches = Stdlib_List.toArray(result)
    let snapshot = Stdlib_Array.map(branches, Stdlib_Array.copy)
    Stdlib_Array.get(branches, 0)->Stdlib.Option.forEach(branch => Stdlib_Array.set(branch, 2, 999))
    to_be(
      (
        [[1, 10, 100], [1, 20, 100], [2, 10, 100], [2, 20, 100]],
        [[1, 10, 999], [1, 20, 100], [2, 10, 100], [2, 20, 100]],
      ),
      expect((snapshot, branches)),
      ...
    )
  })

  it("visits the remaining callbacks after an Option failure", () => {
    let calls = []
    let result = WithOption.traverse(x => {
      calls->Stdlib_Array.push(x)
      if x == 2 {None} else {Some(x)}
    }, [1, 2, 3])
    to_be(([3, 2, 1], None), expect((calls, result)), ...)
  })
})

describe("Array.zip_with checked reads", () => {
  it("raises before another callback when the left input shrinks", () => {
    let xs = [1, 2]
    let calls = []
    let outcome = try {
      Array.zip_with((a, b) => {
        calls->Stdlib_Array.push((a, b))
        xs->Stdlib_Array.pop->ignore
        a + b
      }, xs, [10, 20])->ignore
      None
    } catch {
    | Invalid_argument(message) => Some(message)
    }
    to_be((Some("index out of bounds"), [(1, 10)]), expect((outcome, calls)), ...)
  })

  it("raises before another callback when the right input shrinks", () => {
    let ys = [10, 20]
    let calls = []
    let outcome = try {
      Array.zip_with((a, b) => {
        calls->Stdlib_Array.push((a, b))
        ys->Stdlib_Array.pop->ignore
        a + b
      }, [1, 2], ys)->ignore
      None
    } catch {
    | Invalid_argument(message) => Some(message)
    }
    to_be((Some("index out of bounds"), [(1, 10)]), expect((outcome, calls)), ...)
  })

  it("uses the shorter input and skips callbacks for empty inputs", () => {
    let calls = ref(0)
    let add = (a, b) => {
      calls := calls.contents + 1
      a + b
    }
    let left = Array.zip_with(add, [1], [10, 20])
    let right = Array.zip_with(add, [1, 2], [10])
    let empty_left = Array.zip_with(add, [], [10])
    let empty_right = Array.zip_with(add, [1], [])
    to_be(([11], [11], [], [], 2), expect((left, right, empty_left, empty_right, calls.contents)), ...)
  })

  it("keeps the initial zip length when callbacks append", () => {
    let xs = [1, 2]
    let ys = [10, 20]
    let result = Array.zip_with((a, b) => {
      xs->Stdlib_Array.push(3)
      ys->Stdlib_Array.push(30)
      a + b
    }, xs, ys)
    to_be(([11, 22], 4, 4), expect((result, Stdlib_Array.length(xs), Stdlib_Array.length(ys))), ...)
  })

  it("passes sparse in-bounds elements to the callback", () => {
    let xs: array<option<int>> = %raw(`[1, , 3]`)
    let result = Array.zip_with((a, b) => (a, b), xs, [10, 20, 30])
    to_be([(Some(1), 10), (None, 20), (Some(3), 30)], expect(result), ...)
  })
})

describe("Array.Unfoldable", () => {
  it("handles empty, singleton, and ordered unfolds while invoking the step in seed order", () => {
    let empty = Array.Unfoldable.unfold(_ => None, 0)
    let singleton = Array.Unfoldable.unfold(n =>
      switch n {
      | 0 => Some(42, 1)
      | _ => None
      }
    , 0)
    let seen = []
    let ordered = Array.Unfoldable.unfold(n => {
      Stdlib_Array.push(seen, n)
      switch n > 0 {
      | true => Some(n * 10, n - 1)
      | false => None
      }
    }, 3)
    to_be(([], [42], [30, 20, 10], [3, 2, 1, 0]), expect((empty, singleton, ordered, seen)), ...)
  })

  it("unfolds large sequences without overflowing the call stack", () => {
    let count = 50000
    let result = Array.Unfoldable.unfold(n =>
      switch n < count {
      | true => Some(n, n + 1)
      | false => None
      }
    , 0)
    to_be(
      (count, Some(0), Some(25000), Some(count - 1)),
      expect((
        Stdlib_Array.length(result),
        Stdlib_Array.get(result, 0),
        Stdlib_Array.get(result, 25000),
        Stdlib_Array.get(result, count - 1),
      )),
      ...
    )
  })
})

describe("Array.Foldable.Fold_Map_Plus", () => {
  module WithList = Functors.ArrayF.List.Fold_Map_Plus
  module WithOption = Functors.ArrayF.Option.Fold_Map_Plus
  module WithDict = Array.Foldable.Fold_Map_Plus(Bastet.Dict.Plus)

  it("returns empty without invoking the callback on empty input", () => {
    let calls = ref(0)
    let list_result = WithList.fold_map(x => {
      calls := calls.contents + 1
      list{x}
    }, [])
    let option_result = WithOption.fold_map(x => {
      calls := calls.contents + 1
      Some(x)
    }, [])
    to_be((list{}, None, 0), expect((list_result, option_result, calls.contents)), ...)
  })

  it("preserves element order across multi-element, sparse, and large inputs", () => {
    let expand = x =>
      switch x {
      | 0 => list{}
      | n => list{n, n * 10, n * 100}
      }
    let result = WithList.fold_map(expand, [1, 0, 2, 0, 3])
    let sparse: array<int> = %raw(`[1, , 3]`)
    let sparse_result = WithList.fold_map(x => list{x, x + 10}, sparse)
    let large_input = Stdlib_Array.fromInitializer(~length=3000, i => i)
    let large_result = WithList.fold_map(x => list{x}, large_input)->Stdlib_List.toArray
    to_be(
      (list{1, 10, 100, 2, 20, 200, 3, 30, 300}, list{1, 11, 3, 13}, large_input),
      expect((result, sparse_result, large_result)),
      ...
    )
  })

  it("preserves left-bias for Option.Plus and Dict.Plus", () => {
    let first_even = WithOption.fold_map(x => mod(x, 2) == 0 ? Some(x) : None, [1, 4, 6, 8])
    let no_even = WithOption.fold_map(x => mod(x, 2) == 0 ? Some(x) : None, [1, 3, 5])
    let dict_result = WithDict.fold_map(x => {
      let d = Stdlib_Dict.make()
      Stdlib_Dict.set(d, "shared", x)
      Stdlib_Dict.set(d, Stdlib_Int.toString(x), x * 10)
      d
    }, [1, 2, 3])
    to_be(
      (Some(4), None, Some(1), Some(10), Some(20), Some(30)),
      expect((
        first_even,
        no_even,
        Stdlib_Dict.get(dict_result, "shared"),
        Stdlib_Dict.get(dict_result, "1"),
        Stdlib_Dict.get(dict_result, "2"),
        Stdlib_Dict.get(dict_result, "3"),
      )),
      ...
    )
  })
})

describe("Array.Show", () => {
  module IntShow = Array.Show(Bastet.Int.Show)
  module StringShow = Array.Show(Bastet.String.Show)
  module OptionIntShow = Array.Show({
    type t = option<int>
    let show = x =>
      switch x {
      | None => "None"
      | Some(n) => "Some(" ++ Bastet.Int.Show.show(n) ++ ")"
      }
  })

  it("formats empty, singleton, multi-element, and empty-string arrays", () => {
    to_be(
      ("[]", "[1]", "[1, 2, 3]", "[]", "[, ]", "[, a]"),
      expect((
        IntShow.show([]),
        IntShow.show([1]),
        IntShow.show([1, 2, 3]),
        StringShow.show([""]),
        StringShow.show(["", ""]),
        StringShow.show(["", "a"]),
      )),
      ...
    )
  })

  it("skips sparse holes while formatting explicit undefined values", () => {
    let sparse: array<int> = %raw(`[, 1, , 2, ,]`)
    let all_holes: array<int> = %raw(`[, ,]`)
    let mixed: array<option<int>> = %raw(`[, undefined, , 3]`)
    to_be(
      ("[1, 2]", "[]", "[None, Some(3)]"),
      expect((IntShow.show(sparse), IntShow.show(all_holes), OptionIntShow.show(mixed))),
      ...
    )
  })

  it("calls the element Show once per present element in left-to-right order", () => {
    let calls = []
    module RecordingShow = Array.Show({
      type t = int
      let show = n => {
        Stdlib_Array.push(calls, n)
        Bastet.Int.Show.show(n)
      }
    })
    let sparse: array<int> = %raw(`[, 10, , 20, 30]`)
    let result = RecordingShow.show(sparse)
    to_be(("[10, 20, 30]", [10, 20, 30]), expect((result, calls)), ...)
  })
})
