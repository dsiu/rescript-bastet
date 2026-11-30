module Stdlib_Int = Int
module Stdlib_String = String
open! Bastet
open RescriptMocha.Mocha
open BsChai.Expect.Expect
open BsChai.Expect.Combos.End

type form = {name: string, address: option<string>}
type game = {score: int, disqualified: bool}

// Compile the public BIFUNCTOR witness from examples/Hush.md.
module Hush = (B: Interface.BIFUNCTOR) => {
  let hush = bifunctor => B.bimap(Function.Category.id, Function.const((), ...), bifunctor)
}
module Hush_Result = Hush(Result.Bifunctor)
let _hush_signature: result<'a, 'b> => result<'a, unit> = Hush_Result.hush

describe("Documentation", () => {
  describe("README", () => {
    it(
      "sequences a list of options",
      () => {
        to_be(
          Some(list{"foo", "bar"}),
          expect(Functors.ListF.Option.Traversable.sequence(list{Some("foo"), Some("bar")})),
        )
      },
    )
    it(
      "shows the Fibonacci list",
      () => {
        to_be("[1, 1, 2, 3, 5, 8]", expect(Functors.ListF.Int.Show.show(list{1, 1, 2, 3, 5, 8})))
      },
    )
    it(
      "composes form and address lookups",
      () => {
        let get_form = () => Some({name: "Foo", address: Some("123 Bar St.")})
        let get_address = form => form.address
        let get_form_address = Option.Infix.\">=>"(get_form, get_address, ...)
        to_be(Some("123 Bar St."), expect(get_form_address()))
      },
    )
    it(
      "exposes the typed additive array fold_map",
      () => {
        let fold_map: ('a => int, array<'a>) => int = Functors.ArrayF.Int.Additive.Fold_Map.fold_map
        to_be(6, expect(fold_map(Function.Category.id, [1, 2, 3])))
      },
    )
    it(
      "maps trim over a list",
      () => {
        let trim_all = strings => List.Infix.\"<$>"(Stdlib_String.trim, strings)
        to_be(list{"foo", "bar", "baz"}, expect(trim_all(list{"foo ", "bar", "   baz"})))
      },
    )
    it(
      "combines score and disqualification semigroups",
      () => {
        let total_score = (a, b) => {
          score: Int.Additive.Semigroup.append(a.score, b.score),
          disqualified: Bool.Disjunctive.Semigroup.append(a.disqualified, b.disqualified),
        }
        to_be(
          {score: 6, disqualified: true},
          expect(total_score({score: 4, disqualified: false}, {score: 2, disqualified: true})),
        )
      },
    )
  })
  describe("OptionMonadLaws", () => {
    let compose = Option.Infix.\">=>"
    let positive = x => x > 0 ? Some(x) : None
    let even = x => mod(x, 2) == 0 ? Some(x) : None
    let parse = x => Stdlib_Int.fromString(x)
    let identity = (f, value) => compose(f, Option.Monad.pure, value) == f(value)
    let groupings = (f, g, h, value) =>
      (compose(f, compose(g, h, ...), value), compose(compose(f, g, ...), h, value))
    it("preserves parse identity for 123", () => to_be(true, expect(identity(parse, "123"))))
    it("preserves positive identity for 123", () => to_be(true, expect(identity(positive, 123))))
    it("preserves even identity for 123", () => to_be(true, expect(identity(even, 123))))
    it(
      "associates successful parse positive even for 124",
      () => to_be((Some(124), Some(124)), expect(groupings(parse, positive, even, "124"))),
    )
    it(
      "associates parse positive even for foo",
      () => to_be((None, None), expect(groupings(parse, positive, even, "foo"))),
    )
    let convert = compose(compose(parse, positive, ...), even, ...)
    it("rejects foo", () => to_be(None, expect(convert("foo"))))
    it("rejects odd 123", () => to_be(None, expect(convert("123"))))
    it("accepts even 124", () => to_be(Some(124), expect(convert("124"))))
  })
})
