open Bastet

open RescriptMocha.Mocha
open BsChai.Expect.Expect
open BsChai.Expect.Combos.End

describe("Dual", () => {
  it("reverses the underlying append order", () => {
    module M = Dual.Monoid(Bastet.String.Monoid)
    to_be(Dual.Dual("secondfirst"), expect(M.append(Dual.Dual("first"), Dual.Dual("second"))), ...)
  })
})
