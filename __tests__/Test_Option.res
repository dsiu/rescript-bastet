open! Bastet

open RescriptMocha.Mocha
open BsChai.Expect.Expect
open BsChai.Expect.Combos.End
open BsJsverify.Verify.Arbitrary

module ArbitraryOption: Test.ARBITRARY_A
  with type t<'a> = option<'a>
  and type arbitrary<'a> = arbitrary<'a> = {
  type t<'a> = option<'a>

  type arbitrary<'a> = arbitrary<'a>

  let make = arb_option

  let make_bound = arb_option
}

module ArbitraryOptionInt: Test.ARBITRARY
  with type t = option<int>
  and type arbitrary<'a> = arbitrary<'a> = {
  type t = option<int>

  type arbitrary<'a> = arbitrary<'a>

  let make = arb_option(arb_int(-1000, 1000))
}

module TestOption = Test.Option(
  MochaI.Test,
  JsVerifyI.Quickcheck,
  ArbitraryOptionInt,
  ArbitraryOption,
)

describe("Option", () => {
  MochaI.run(TestOption.suites)

  it("combines present payloads in order and treats None as the identity", () => {
    module M = Option.Monoid(String.Semigroup)
    module IM = Option.Monoid(Int.Additive.Semigroup)
    let pairs = [(Some("a"), Some("b")), (Some("a"), None), (None, Some("b")), (None, None)]
    to_be(
      ([Some("ab"), Some("a"), Some("b"), None], None, Some(7), Some(4)),
      expect((
        pairs->Stdlib.Array.map(((left, right)) => M.append(left, right)),
        M.empty,
        IM.append(Some(3), Some(4)),
        IM.append(IM.empty, Some(4)),
      )),
      ...
    )
  })

  it("renders Some with the provided formatter and None without invoking it", () => {
    let calls = ref(0)
    module S = Option.Show({
      type t = int
      let show = n => {
        calls := calls.contents + 1
        "[" ++ Int.Show.show(n) ++ "]"
      }
    })
    let absent = S.show(None)
    let absent_calls = calls.contents
    let present = S.show(Some(7))
    to_be(("Some([7])", "None", 0, 1), expect((present, absent, absent_calls, calls.contents)), ...)
  })
})
