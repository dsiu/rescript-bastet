open RescriptMocha.Mocha
open BsChai.Expect.Expect
open BsChai.Expect.Combos.End

let show_int = x => Int.toString(x)

module Optional = {
  let pure = x => Some(x)
  let map = (f, x) =>
    switch x {
    | Some(x) => Some(f(x))
    | None => None
    }
  let flatten = x =>
    switch x {
    | Some(x) => x
    | None => None
    }
  let flat_map = (f, x) => flatten(map(f, x))
  let compose = (f, g, x) => flat_map(g, f(x))
}

module Callback = {
  type io<'a> = ('a => unit) => unit
  let pure = x => cb => cb(x)
  let map: ('a => 'b, io<'a>) => io<'b> = (f, x) => cb => x(value => cb(f(value)))
  let flat_map = (f, x) => cb => x(value => f(value)(cb))
  let compose = (f, g, x) => flat_map(g, f(x))
  let double = x => cb => cb(x * 2)
  let add_ten = x => cb => cb(x + 10)
  let stringify = x => cb => cb(show_int(x))
  let identity = (f, cb) => compose(f, pure, 123)(a => f(123)(b => cb(a == b)))
}

type user_details = {phone_number: option<int>, address: option<string>}
type user = {name: string, details: option<user_details>}

let id = x => x
let compose = (f, g, x) => f(g(x))
let _compose_signature: ('a => 'b, 'c => 'a, 'c) => 'b = compose
let _magma_signatures: (
  (int, int) => int,
  (int, int) => int,
  (float, float) => float,
  (float, float) => float,
  (bool, bool) => bool,
  (bool, bool) => bool,
) = (
  (a, b) => a + b,
  (a, b) => a - b,
  (a, b) => a +. b,
  (a, b) => a /. b,
  (a, b) => a && b,
  (a, b) => a || b,
)

describe("Documentation standalone examples", () => {
  it("ArrayMap.md", () =>
    to_be(
      ([2, 4, 6], ["1", "2", "3"]),
      expect((Array.map([1, 2, 3], x => x * 2), Array.map([1, 2, 3], show_int))),
    )
  )
  it("IdentityFn.md", () => to_be((123, "foo"), expect((id(123), id("foo")))))
  it("ListFunctor.md", () => {
    let xs = list{1, 2, 3}
    let increment = x => x + 1
    to_be(
      (true, true),
      expect((
        List.map(xs, id) == xs,
        List.map(List.map(xs, increment), show_int) ==
          List.map(xs, compose(show_int, increment, ...)),
      )),
    )
  })
  it("OptionFunctor.md", () => {
    let increment = x => x + 1
    to_be(
      (true, true),
      expect((
        Optional.map(id, Some(123)) == Some(123),
        Optional.map(show_int, Optional.map(increment, Some(123))) ==
          Optional.map(compose(show_int, increment, ...), Some(123)),
      )),
    )
  })
  it("Associativity.md", () =>
    to_be((true, true), expect((1 + (2 + 3) == 1 + 2 + 3, 1 * (2 * 3) == 1 * 2 * 3)))
  )
  it("IdentityElement.md", () =>
    to_be((true, true, true), expect((10 + 0 == 10, 5 * 1 == 5, "foo" ++ "" == "foo")))
  )
  it("AdditiveMonoid.md", () =>
    to_be((0, true, true), expect((0, 10 + 0 == 10, 1 + (2 + 3) == 1 + 2 + 3)))
  )
  it("MultiplicativeMonoid.md", () =>
    to_be((1, true, true), expect((1, 10 * 1 == 10, 1 * (2 * 3) == 1 * 2 * 3)))
  )
  it("ConjunctiveMonoid.md", () =>
    to_be(
      (true, true, true),
      expect((
        true,
        (false && true) == false,
        (true && (true && false)) == (true && true && false),
      )),
    )
  )
  it("DisjunctiveMonoid.md", () =>
    to_be(
      (false, true, true),
      expect((
        false,
        (true || false) == true,
        (true || (true || false)) == (true || true || false),
      )),
    )
  )
  it("ListMonoid.md", () => {
    let append = List.concat
    to_be(
      (list{}, true, true),
      expect((
        list{},
        append(list{1, 2, 3}, list{}) == list{1, 2, 3},
        append(list{1}, append(list{2, 3}, list{4})) ==
          append(append(list{1}, list{2, 3}), list{4}),
      )),
    )
  })
  it("OptionMonoid.md", () => {
    let append = (a, b) =>
      switch a {
      | Some(x) => Some(x)
      | None => b
      }
    to_be(
      (None, Some(#foo), Some(#foo), Some(#foo)),
      expect((
        None,
        append(Some(#foo), None),
        append(None, append(Some(#foo), Some(#bar))),
        append(append(None, Some(#foo)), Some(#bar)),
      )),
    )
  })
  it("OptionMonad.md", () => {
    let fetch_user = name =>
      switch name {
      | "Risto" => Some({name, details: Some({phone_number: None, address: Some("123 Foo St")})})
      | _ => None
      }
    let get_details = user => user.details
    let get_address = details => details.address
    to_be(
      (Some("123 Foo St"), Some("123 Foo St")),
      expect((
        Optional.flat_map(get_address, Optional.flat_map(get_details, fetch_user("Risto"))),
        Optional.compose(Optional.compose(fetch_user, get_details, ...), get_address, "Risto"),
      )),
    )
  })
  it("IOMonad.md", () => {
    let observations = ref([])
    let observe = x => observations := Array.concat(observations.contents, [x])
    Callback.identity(Callback.double, observe)
    Callback.identity(Callback.add_ten, observe)
    Callback.identity(Callback.stringify, observe)
    Callback.compose(
      Callback.double,
      Callback.compose(Callback.add_ten, Callback.stringify, ...),
      123,
    )(
      a =>
        Callback.compose(
          Callback.compose(Callback.double, Callback.add_ten, ...),
          Callback.stringify,
          123,
        )(b => observe(a == b)),
    )
    to_be([true, true, true, true], expect(observations.contents))
  })
  it("CategoryMonoid.md", () => {
    let increment = x => x + 1
    let double = x => x * 2
    to_be(
      (true, true),
      expect((
        compose(show_int, id, 123) == show_int(123),
        compose(show_int, compose(increment, double, ...), 123) ==
          compose(compose(show_int, increment, ...), double, 123),
      )),
    )
  })
})
