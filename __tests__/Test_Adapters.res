open RescriptMocha.Mocha
open BsChai.Expect.Expect
open BsChai.Expect.Combos.End

describe("Quickcheck adapter", () => {
  module Q = JsVerifyI.Quickcheck
  let a = Q.arbitrary_int
  let counts = [0, 0, 0, 0]
  let record = index => {
    counts[index] = counts->Array.get(index)->Option.getOr(0) + 1
    true
  }
  Q.property(~count=1, ~name="runs a unary property", a, _ => record(0))()
  Q.property2(~count=2, ~name="runs a binary property", a, a, (_, _) => record(1))()
  Q.property3(~count=3, ~name="runs a ternary property", a, a, a, (_, _, _) => record(2))()
  Q.property4(~count=4, ~name="runs a quaternary property", a, a, a, a, (_, _, _, _) => record(3))()
  it("honors the requested trial count at every arity", () =>
    to_be([1, 2, 3, 4], expect(counts), ...)
  )
})
