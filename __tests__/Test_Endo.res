open Bastet

open RescriptMocha.Mocha
open BsChai.Expect.Expect
open BsChai.Expect.Combos.End

describe("Endo", () => {
  it("applies the right function before the left", () => {
    let Endo.Endo(composed) = Endo.Monoid.append(Endo.Endo(x => x + 1), Endo.Endo(x => x * 2))
    to_be(7, expect(composed(3)), ...)
  })
})
