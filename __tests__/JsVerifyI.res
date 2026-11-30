open Bastet

module Quickcheck: Test.QUICKCHECK
  with type t = unit => unit
  and type arbitrary<'a> = BsJsverify.Verify.Arbitrary.arbitrary<'a> = {
  type t = unit => unit

  type arbitrary<'a> = BsJsverify.Verify.Arbitrary.arbitrary<'a>

  let arbitrary_int = BsJsverify.Verify.Arbitrary.arb_int(-1000, 1000)

  let default_name = ""

  module P = BsJsverify.Verify.Property

  let check = (name, count, prop) =>
    MochaI.Test.test(name, () => P.assert'(~prop, ~options=P.options(~tests=?count, ~quiet=true, ()), ()))

  let property = (~count=?, ~name=default_name, arbitrary, a) =>
    check(name, count, P.forall1'(arbitrary, a))

  let property2 = (~count=?, ~name=default_name, arbitrary, a, b) =>
    check(name, count, P.forall2'(arbitrary, a, b))

  let property3 = (~count=?, ~name=default_name, arbitrary, a, b, c) =>
    check(name, count, P.forall3'(arbitrary, a, b, c))

  let property4 = (~count=?, ~name=default_name, arbitrary, a, b, c, d) =>
    check(name, count, P.forall4'(arbitrary, a, b, c, d))
}
