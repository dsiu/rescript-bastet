open RescriptMocha.Mocha
open BsChai.Expect.Expect
open BsChai.Expect.Combos.End

describe("Standalone Dict helpers", () => {
  it("merges own entries into a fresh dictionary with left precedence", () => {
    let left: dict<int> = %raw(`Object.assign(Object.create({inherited: 4}), {shared: 1, left: 2})`)
    let right = dict{"shared": 9, "right": 3}
    let merged = Bastet.Dict.merge(left, right)
    let another = Bastet.Dict.merge(dict{"other": 5}, dict{})

    let expected = (
      [("shared", 1), ("right", 3), ("left", 2)],
      [("other", 5)],
      [("shared", 1), ("left", 2)],
      [("shared", 9), ("right", 3)],
    )
    to_be(expected, expect((
      Dict.toArray(merged), Dict.toArray(another), Dict.toArray(left), Dict.toArray(right),
    )), ...)
  })

  it("ignores enumerable symbol keys in merge and Alt", () => {
    let left: dict<int> = %raw(`({left: 1, [Symbol("left")]: 2})`)
    let right: dict<int> = %raw(`({right: 3, [Symbol("right")]: 4})`)
    let symbol_count: dict<int> => int = %raw(`dict => Object.getOwnPropertySymbols(dict).length`)
    let merged = Bastet.Dict.merge(left, right)
    let alternate = Bastet.Dict.Alt.alt(left, right)
    to_be((0, 0), expect((symbol_count(merged), symbol_count(alternate))), ...)
  })

  it("folds only own values in enumeration order", () => {
    let input: dict<int> = %raw(`Object.assign(Object.create({inherited: 4}), {first: 1, second: 2})`)
    let values = Bastet.Dict.fold_left((acc, value) => acc * 10 + value, 0, input)
    to_be(12, expect(values), ...)
  })

  it("folds a snapshot of own keys and reads values at each callback", () => {
    let input = dict{"first": 1, "second": 2}
    let keys = Bastet.Dict.fold_left_keys((acc, key, value) => {
      Array.push(acc, (key, value))
      Dict.set(input, "second", 3)
      Dict.set(input, "added", 4)
      acc
    }, [], input)
    to_be([("first", 1), ("second", 3)], expect(keys), ...)
  })
})
