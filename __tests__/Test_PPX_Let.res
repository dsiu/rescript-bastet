module Stdlib_Array = Array
module Stdlib_Option = Option

open! Bastet

open RescriptMocha.Mocha
open BsChai.Expect.Expect
open BsChai.Expect.Combos.End

module CallbackMonad: Interface.MONAD with type t<'a> = ('a => unit) => unit = {
  type t<'a> = ('a => unit) => unit

  let map = (f, ta) => cb => ta(a => cb(f(a)))

  let apply = (tf, ta) => cb => {
    let state = ref(None)
    tf(f =>
      switch state.contents {
      | Some(#a(a)) => cb(f(a))
      | _ => state := Some(#f(f))
      }
    )
    ta(a =>
      switch state.contents {
      | Some(#f(f)) => cb(f(a))
      | _ => state := Some(#a(a))
      }
    )
  }

  let pure = a => cb => cb(a)

  let flat_map = (ta, f) => cb => ta(a => f(a)(cb))
}

module PPXLet = PPX_Let.Make(CallbackMonad)

let controlled = (label, subscriptions) => {
  let callback = ref(None)
  let subscribe = cb => {
    Stdlib_Array.push(subscriptions, label)
    callback := Some(cb)
  }
  let resolve = value => Stdlib_Option.getOrThrow(callback.contents)(value)
  (subscribe, resolve)
}

let bind_both = (ta, tb) => {
  open PPXLet.Let_syntax
  bind(ta, a => bind(tb, b => return((a, b))))
}

describe("PPX_Let", () => {
  it("maps a returned value without subscribing twice", () => {
    open PPXLet.Let_syntax
    let subscriptions = []
    let results = []
    let (source, resolve) = controlled("source", subscriptions)
    map(source, ~f=x => x * 2)(x => Stdlib_Array.push(results, x)->ignore)
    resolve(7)
    Open_on_rhs.return(9)(x => Stdlib_Array.push(results, x)->ignore)
    to_be((["source"], [14, 9]), expect((subscriptions, results)), ...)
  })

  it("bind subscribes to the second callback only after the first resolves", () => {
    let subscriptions = []
    let results = []
    let (left, resolve_left) = controlled("left", subscriptions)
    let (right, resolve_right) = controlled("right", subscriptions)
    bind_both(left, right)(value => Stdlib_Array.push(results, value)->ignore)
    let before = Stdlib_Array.copy(subscriptions)
    resolve_left(7)
    let before_right = Stdlib_Array.copy(results)
    resolve_right("done")
    to_be(
      (["left"], ["left", "right"], [], [(7, "done")]),
      expect((before, subscriptions, before_right, results)),
      ...
    )
  })

  it("both subscribes immediately and preserves operand order in either settlement order", () => {
    let run = right_first => {
      let subscriptions = []
      let results = []
      let (left, resolve_left) = controlled("left", subscriptions)
      let (right, resolve_right) = controlled("right", subscriptions)
      PPXLet.Let_syntax.both(left, right)(value => Stdlib_Array.push(results, value)->ignore)
      let before = Stdlib_Array.copy(subscriptions)
      let (first, second) = right_first
        ? (() => resolve_right("done"), () => resolve_left(7))
        : (() => resolve_left(7), () => resolve_right("done"))
      first()
      let partial = Stdlib_Array.copy(results)
      second()
      (before, subscriptions, partial, results)
    }
    let expected = (["left", "right"], ["left", "right"], [], [(7, "done")])
    to_be((expected, expected), expect((run(false), run(true))), ...)
  })
})
