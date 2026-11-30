// prevent Bastet shadowing Promise
module Stdlib_Int = Int
module Stdlib_Promise = Promise

open! Bastet

open RescriptMocha.Mocha
open BsChai.Expect.Expect
open BsChai.Expect.Combos.End
open BsJsverify.Verify.Arbitrary
open BsJsverify.Verify.Property

let \"<." = {
  open Function.Infix
  \"<."
}

@@ocaml.text(" Note: Promises are not actually Monads because you can't have
    Promise.t(Promise.t('a))
    Even though it's a valid bucklescript signature ")

module ComparePromise = {
  type t<'a> = promise<'a>

  let eq = (a, b) =>
    Obj.magic(Stdlib_Promise.then(a, a' => Stdlib_Promise.then(b, b' => Stdlib_Promise.resolve(a' == b'))))
}

exception TestRejection

@val external after_microtasks: (unit => unit) => unit = "setImmediate"

describe("Promise", () => {
  let promise = Stdlib_Promise.resolve

  RescriptMocha.Promise_.it("propagates rejected values without running callbacks", async () => {
    let input = Stdlib_Promise.withResolvers()
    let calls = ref(0)
    let f = n => {
      calls := calls.contents + 1
      n + 1
    }
    let saw_rejection = async value => {
      try {
        let _ = await value
        false
      } catch {
      | TestRejection => true
      }
    }
    let mapped = saw_rejection(Promise.Functor.map(f, input.promise))
    let applied = saw_rejection(Promise.Apply.apply(Stdlib_Promise.resolve(f), input.promise))
    input.reject(TestRejection)
    to_be((true, true, 0), expect((await mapped, await applied, calls.contents)), ...)
  })

  RescriptMocha.Promise_.it("rejects when either operand fails while the other is pending", async () => {
    let check = async reject_argument => {
      let fn = Stdlib_Promise.withResolvers()
      let argument = Stdlib_Promise.withResolvers()
      // Observe the source separately so a failure in Apply fails the assertion, not the runner.
      argument.promise->Stdlib_Promise.catch(_ => Stdlib_Promise.resolve(0))->ignore
      let result = Promise.Apply.apply(fn.promise, argument.promise)
      let outcome = async () => {
        try {
          let _ = await result
          #fulfilled
        } catch {
        | TestRejection => #rejected
        }
      }
      let next_turn = Stdlib_Promise.make((resolve, _) =>
        after_microtasks(() => resolve(#pending))
      )
      if reject_argument {
        argument.reject(TestRejection)
      } else {
        fn.reject(TestRejection)
      }
      await Stdlib_Promise.race([outcome(), next_turn])
    }
    to_be((#rejected, #rejected), expect((await check(true), await check(false))), ...)
  })

  describe("Functor", () => {
    module V = Verify.Compare.Functor(Promise.Functor, ComparePromise)
    async_property1(
      "should satisfy identity",
      arb_nat,
      \"<."(\"<."(o => Obj.magic(o, ...), V.identity), promise),
    )
    async_property1(
      "should satisfy composition",
      arb_nat,
      \"<."(
        \"<."(o => Obj.magic(o, ...), V.composition(\"++"("!", ...), Stdlib_Int.toString(_), ...)),
        promise,
      ),
    )
  })
  describe("Apply", () => {
    module V = Verify.Compare.Apply(Promise.Apply, ComparePromise)
    async_property1(
      "should satisfy associative composition",
      arb_nat,
      \"<."(
        \"<."(
          o => Obj.magic(o),
          V.associative_composition(
            Stdlib_Promise.resolve(\"++"("!", ...)),
            Stdlib_Promise.resolve(Stdlib_Int.toString(_)),
            ...
          ),
        ),
        promise,
      ),
    )
  })
  describe("Applicative", () => {
    module V = Verify.Compare.Applicative(Promise.Applicative, ComparePromise)
    async_property1(
      "should satisfy identity",
      arb_nat,
      \"<."(\"<."(o => Obj.magic(o, ...), V.identity), promise),
    )
    async_property1(
      "should satisfy homomorphism",
      arb_nat,
      \"<."(o => Obj.magic(o, ...), V.homomorphism(Stdlib_Int.toString(_), ...)),
    )
  })
})
