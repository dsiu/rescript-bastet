// prevent Bastet shadowing Option, Float, Result
module Stdlib_Int = Int
module Stdlib_List = List
module Stdlib_Dict = Dict
module Stdlib_Array = Array
module Stdlib_Option = Option

open! Bastet

open RescriptMocha.Mocha
open BsChai.Expect.Expect
open BsChai.Expect.Combos.End
open BsJsverify.Verify.Arbitrary
open BsJsverify.Verify.Property

let id = Function.Category.id

let \"<." = Function.Infix.\"<."

let has_own_proto: dict<'a> => bool = %raw(`d => Object.prototype.hasOwnProperty.call(d, "__proto__")`)
let has_leaked: dict<'a> => bool = %raw(`d => "leaked" in d`)

describe("Dict", () => {
  it("folds own values in key order and preserves the empty identities", () => {
    module F = Dict.Foldable
    module M = F.Fold_Map(String.Monoid)
    module P = F.Fold_Map_Plus(List.Plus)
    let source: dict<string> = %raw(`Object.assign(Object.create({inherited: "hidden"}), {b: "b", a: "a"})`)
    let empty = Stdlib_Dict.make()
    to_be(
      ("i>b>a", "b>a>i", "i", "ba", "", list{"b", "a"}, list{}),
      expect((
        F.fold_left((a, x) => a ++ ">" ++ x, "i", source),
        F.fold_right((x, a) => x ++ ">" ++ a, "i", source),
        F.fold_right((x, a) => x ++ ">" ++ a, "i", empty),
        M.fold_map(Function.Category.id, source),
        M.fold_map(Function.Category.id, empty),
        P.fold_map(x => list{x}, source),
        P.fold_map(x => list{x}, empty),
      )),
      ...
    )
  })

  it("inserts __proto__ as an own key without mutating the prototype", () => {
    let target: dict<dict<int>> = Stdlib_Dict.make()
    let payload = dict{"leaked": 1}
    let output = Dict.insert("__proto__", payload, target)
    to_be(
      (true, true, false, Some(1)),
      expect((
        output === target,
        has_own_proto(output),
        has_leaked(output),
        output->Stdlib_Dict.get("__proto__")->Stdlib_Option.flatMap(d => Stdlib_Dict.get(d, "leaked")),
      )),
      ...
    )
  })
  describe("Functor", () => {
    it("should map only own enumerable keys", () => {
      let input: dict<int> = %raw(`Object.assign(Object.create({inherited: 2}), {own: 1})`)
      let trace = []
      let output = Dict.Functor.map(value => {
        Stdlib_Array.push(trace, value)
        value * 10
      }, input)
      to_be((["own"], [("own", 10)], [1]), expect((
        Stdlib_Dict.keysToArray(output), Stdlib_Dict.toArray(output), trace,
      )), ...)
    })
    it("should not map dictionaries without own keys", () => {
      let inherited_only: dict<int> = %raw(`Object.create({inherited: 2})`)
      let trace = []
      let map = input => Dict.Functor.map(value => {
        Stdlib_Array.push(trace, value)
        value * 10
      }, input)
      let inherited_output = map(inherited_only)
      let empty_output = map(Stdlib_Dict.make())
      to_be(([], [], []), expect((
        Stdlib_Dict.toArray(inherited_output), Stdlib_Dict.toArray(empty_output), trace,
      )), ...)
    })
    it("should map ordinary own keys in order", () => {
      let trace = []
      let output = Dict.Functor.map(value => {
        Stdlib_Array.push(trace, value)
        value * 10
      }, Dict.unsafe_from_object({"first": 1, "second": 2}))
      to_be(([("first", 10), ("second", 20)], [1, 2]), expect((
        Stdlib_Dict.toArray(output), trace,
      )), ...)
    })
    it("should read each value when its mapper runs", () => {
      let input = Dict.unsafe_from_object({"first": 1, "second": 2})
      let trace = []
      let output = Dict.Functor.map(value => {
        Stdlib_Array.push(trace, value)
        Stdlib_Dict.set(input, "second", 3)
        Stdlib_Dict.set(input, "added", 4)
        value * 10
      }, input)
      to_be(([("first", 10), ("second", 30)], [1, 3]), expect((
        Stdlib_Dict.toArray(output), trace,
      )), ...)
    })
    it("should preserve __proto__ as an own key without mutating the prototype", () => {
      let input: dict<dict<int>> = %raw(`JSON.parse('{"__proto__":{"leaked":1},"a":{"x":2}}')`)
      let output = Dict.Functor.map(id, input)
      to_be(
        (["__proto__", "a"], true, false),
        expect((Stdlib_Dict.keysToArray(output), has_own_proto(output), has_leaked(output))),
        ...
      )
    })
    module V = Verify.Functor(Dict.Functor)
    property1("should satisfy identity", arb_dict(arb_nat), V.identity)
    property1(
      "should satisfy composition",
      arb_dict(arb_nat),
      a => V.composition(\"++"("!", ...), Stdlib_Int.toString(_), a),
    )
  })
  describe("Apply", () => {
    it("should apply only to own enumerable keys", () => {
      let input: dict<int> = %raw(`Object.assign(Object.create({inherited: 2}), {own: 1})`)
      let trace = []
      let functions = Stdlib_Dict.fromArray([("f", value => {
        Stdlib_Array.push(trace, value)
        value + 1
      })])
      let output = Dict.Apply.apply(functions, input)
      to_be((["own"], [("own", 2)], [1]), expect((
        Stdlib_Dict.keysToArray(output), Stdlib_Dict.toArray(output), trace,
      )), ...)
    })
    it("should run both functions and retain the first result at each key", () => {
      let trace = []
      let functions = Stdlib_Dict.fromArray([
        ("first", value => {
          Stdlib_Array.push(trace, ("first", value))
          value + 1
        }),
        ("second", value => {
          Stdlib_Array.push(trace, ("second", value))
          value * 10
        }),
      ])
      let output = Dict.Apply.apply(functions, dict{"a": 2, "b": 3})
      to_be(
        ([("a", 3), ("b", 4)], [("first", 2), ("first", 3), ("second", 2), ("second", 3)]),
        expect((Stdlib_Dict.toArray(output), trace)),
        ...
      )
    })
    it("should resnapshot input keys per function and keep first values in merge order", () => {
      let input = dict{"a": 1, "b": 2}
      let trace = []
      let functions = dict{
        "first": value => {
          Stdlib_Array.push(trace, value)
          Stdlib_Dict.delete(input, "a")
          Stdlib_Dict.set(input, "c", 3)
          value * 10
        },
        "second": value => {
          Stdlib_Array.push(trace, value)
          value * 100
        },
      }
      let result = Dict.Apply.apply(functions, input)
      to_be(
        ([("b", 20), ("c", 300), ("a", 10)], [1, 2, 2, 3]),
        expect((Stdlib_Dict.toArray(result), trace)),
        ...
      )
    })
    it("should preserve __proto__ as an own key without mutating the prototype", () => {
      let input: dict<dict<int>> = %raw(`JSON.parse('{"__proto__":{"inherited":1},"own":{"x":2}}')`)
      let result = Dict.Apply.apply(dict{"f": id}, input)
      let has_inherited = %raw(`value => "inherited" in value`)
      to_be(
        (["__proto__", "own"], false),
        expect((Stdlib_Dict.keysToArray(result), has_inherited(result))),
        ...
      )
    })
    it("should not invoke prototype setters when __proto__ maps to an object", () => {
      let trace = []
      let input: dict<int> = %raw(`JSON.parse('{"__proto__":0,"x":1}')`)
      let accessor_value: array<int> => int = %raw(`trace => ({
        set x(value) {
          Object.defineProperty(this, "x", {
            enumerable: true,
            get() { trace.push(value); return value; }
          });
        }
      })`)
      let functions = dict{
        "first": value => value + 1,
        "second": value => value == 0 ? accessor_value(trace) : value + 2,
      }
      let result = Dict.Apply.apply(functions, input)
      to_be(([("__proto__", 1), ("x", 2)], []), expect((Stdlib_Dict.toArray(result), trace)), ...)
    })
    it("should follow the latest key order even when the keys are unchanged", () => {
      let input = dict{"a": 1, "b": 2}
      let functions = dict{
        "first": value => {
          Stdlib_Dict.delete(input, "a")
          Stdlib_Dict.set(input, "a", 1)
          value * 10
        },
        "second": value => value * 100,
      }
      let result = Dict.Apply.apply(functions, input)
      to_be([("b", 20), ("a", 10)], expect(Stdlib_Dict.toArray(result)), ...)
    })
    module V = Verify.Apply(Dict.Apply)
    property1(
      "should satisfy associative composition",
      arb_dict(arb_nat),
      n =>
        V.associative_composition(
          Stdlib_Dict.fromArray(Stdlib_List.toArray(list{("g", \"++"("!", ...))})),
          Stdlib_Dict.fromArray(Stdlib_List.toArray(list{("f", Stdlib_Int.toString(_))})),
          n,
        ),
    )
  })
  describe("Alt", () => {
    it("should preserve __proto__ as an own key with left precedence without mutating the prototype", () => {
      let left: dict<dict<int>> = %raw(`JSON.parse('{"__proto__":{"leaked":1},"a":{"x":2}}')`)
      let right: dict<dict<int>> = %raw(`JSON.parse('{"__proto__":{"leaked":9},"b":{"y":3}}')`)
      let merged = Dict.Alt.alt(left, right)
      to_be(
        (true, false, Some(1), ["__proto__", "b", "a"]),
        expect((
          has_own_proto(merged),
          has_leaked(merged),
          merged->Stdlib_Dict.get("__proto__")->Stdlib_Option.flatMap(d => Stdlib_Dict.get(d, "leaked")),
          Stdlib_Dict.keysToArray(merged),
        )),
        ...
      )
    })
    module V = Verify.Alt(Dict.Alt)
    property3(
      "should satisfy associativity",
      arb_dict(arb_nat),
      arb_dict(arb_nat),
      arb_dict(arb_nat),
      V.associativity,
    )
    property2(
      "should satisfy distributivity",
      arb_dict(arb_nat),
      arb_dict(arb_nat),
      V.distributivity(Stdlib_Int.toString(_), ...),
    )
  })
  describe("Plus", () => {
    it("should freeze Plus.empty against accidental mutation", () => {
      let mutates_safely = try {
        let _ = Dict.insert("k", 1, Dict.Plus.empty)
        false
      } catch {
      | _ => true
      }
      let proto_mutates_safely = try {
        let _ = Dict.insert("__proto__", 1, Dict.Plus.empty)
        false
      } catch {
      | _ => true
      }
      to_be(
        (true, true, true, []),
        expect((
          Object.isFrozen(Dict.Plus.empty),
          mutates_safely,
          proto_mutates_safely,
          Stdlib_Dict.keysToArray(Dict.Plus.empty),
        )),
        ...
      )
    })
    module V = Verify.Plus(Dict.Plus)
    it("should satisfy annihalation", () => to_be(true, expect(V.annihalation(Stdlib_Int.toString(_))), ...))
    property1("should satisfy identity", arb_dict(arb_nat), V.identity)
  })
  describe("Foldable", () =>
    it(
      "should do a left fold",
      () => {
        to_be(
          6,
          expect(
            Dict.Foldable.fold_left(\"+", 0, Dict.unsafe_from_object({"a": 1, "b": 2, "c": 3})),
          ),
          ...
        )

        to_be(
          2,
          expect(
            Dict.Foldable.fold_left(\"-", 10, Dict.unsafe_from_object({"a": 1, "b": 3, "c": 4})),
          ),
          ...
        )
      },
    )
  )
  describe("Traversable", () => {
    module T = Dict.Traversable(Option.Applicative)
    module List_Traversable = Dict.Traversable(List.Applicative)

    it("should preserve independent List choices for each key", () => {
      let input = dict{"a": 1, "b": 2}
      let choices = value => list{value, value + 10}
      let results = List_Traversable.traverse(choices, input)
      let first_as_option = xs =>
        switch xs {
        | list{first, ..._} => Some(first)
        | list{} => None
        }
      let first_choices = T.traverse(value => first_as_option(choices(value)), input)
      let combinations = results->Stdlib_List.map(Stdlib_Dict.toArray)
      let independent =
        switch results {
        | list{first, ...rest} =>
          Stdlib_Dict.set(first, "a", 99)
          rest->Stdlib_List.map(Stdlib_Dict.toArray)
        | list{} => list{}
        }
      let remaining = list{
        [("a", 1), ("b", 12)],
        [("a", 11), ("b", 2)],
        [("a", 11), ("b", 12)],
      }
      to_be(
        (list{[("a", 1), ("b", 2)], ...remaining}, Some([("a", 1), ("b", 2)]), remaining),
        expect((
          combinations,
          Option.Functor.map(Stdlib_Dict.toArray, first_choices),
          independent,
        )),
        ...
      )
    })
    it("should preserve __proto__ as an own key without mutating the prototype", () => {
      let input: dict<dict<int>> = %raw(`JSON.parse('{"__proto__":{"leaked":1},"a":{"x":2}}')`)
      let result = switch T.traverse(v => Some(v), input) {
      | Some(output) =>
        Some((Stdlib_Dict.keysToArray(output), has_own_proto(output), has_leaked(output)))
      | None => None
      }
      to_be(Some((["__proto__", "a"], true, false)), expect(result), ...)
    })
    it(
      "should sequence the dict",
      () => {
        let input = dict{"a": Some(123), "b": Some(456), "c": Some(789)}
        let success = switch T.sequence(input) {
        | Some(output) =>
          let entries = Stdlib_Dict.toArray(output)
          Stdlib_Dict.set(output, "a", 0)
          Some(entries)
        | None => None
        }
        let failure = T.sequence(dict{"a": Some(123), "b": None, "c": Some(789)})
        to_be(
          (Some([("a", 123), ("b", 456), ("c", 789)]), Some(Some(123)), None),
          expect((success, Stdlib_Dict.get(input, "a"), failure)),
          ...
        )
      },
    )
    it("should handle empty and single-key dicts with fresh outputs", () => {
      module Pair_App = {
        type t<'a> = ('a, 'a)
        let map = (f, (a, b)) => (f(a), f(b))
        let apply = ((f, g), (a, b)) => (f(a), g(b))
        let pure = a => (a, a)
      }
      module Pair_Traversable = Dict.Traversable(Pair_App)
      let (left_empty, right_empty) = Pair_Traversable.traverse(v => (v, v), Stdlib_Dict.make())
      let single = T.traverse(v => Some(v * 2), dict{"only": 7})
      let single_none = T.traverse(_ => None, dict{"only": 7})
      to_be(
        (false, [], Some([("only", 14)]), None),
        expect((
          left_empty === right_empty,
          Stdlib_Dict.toArray(left_empty),
          Option.Functor.map(Stdlib_Dict.toArray, single),
          single_none,
        )),
        ...
      )
    })
    it("should preserve key order, effect order, callback order, and branch independence on multi-key dicts", () => {
      module Writer_Traversable = Dict.Traversable(Tuple.Applicative(String.Monoid))
      module Result_Traversable = Dict.Traversable(
        Result.Applicative({
          type t = string
        }),
      )
      let input = dict{"k1": 1, "k2": 2, "k3": 3, "k4": 4, "k5": 5, "k6": 6}
      let calls = []
      let (log, written) = Writer_Traversable.traverse(v => {
        Stdlib_Array.push(calls, v)
        (Stdlib_Int.toString(v) ++ "-", v * 10)
      }, input)
      let result_err = Result_Traversable.traverse(
        v => v == 2 ? Error("e2") : v == 5 ? Error("e5") : Ok(v),
        input,
      )
      let branches = List_Traversable.traverse(
        v => v == 2 || v == 5 ? list{v, -v} : list{v},
        input,
      )
      let branch_entries = branches->Stdlib_List.map(Stdlib_Dict.toArray)
      let after_mutation = switch branches {
      | list{first, ...rest} =>
        Stdlib_Dict.set(first, "k1", 999)
        rest->Stdlib_List.map(d => Stdlib_Dict.get(d, "k1"))
      | list{} => list{}
      }
      let expected_branches = list{
        [("k1", 1), ("k2", 2), ("k3", 3), ("k4", 4), ("k5", 5), ("k6", 6)],
        [("k1", 1), ("k2", 2), ("k3", 3), ("k4", 4), ("k5", -5), ("k6", 6)],
        [("k1", 1), ("k2", -2), ("k3", 3), ("k4", 4), ("k5", 5), ("k6", 6)],
        [("k1", 1), ("k2", -2), ("k3", 3), ("k4", 4), ("k5", -5), ("k6", 6)],
      }
      to_be(
        (
          "1-2-3-4-5-6-",
          [("k1", 10), ("k2", 20), ("k3", 30), ("k4", 40), ("k5", 50), ("k6", 60)],
          [1, 2, 3, 4, 5, 6],
          Error("e2"),
          expected_branches,
          list{Some(1), Some(1), Some(1)},
        ),
        expect((log, Stdlib_Dict.toArray(written), calls, result_err, branch_entries, after_mutation)),
        ...
      )
    })
    it("should ignore inherited and symbol keys and read each value when its callback runs", () => {
      let input: dict<int> = %raw(`Object.assign(Object.create({inherited: 99}), {first: 1, second: 2, [Symbol("sym")]: 3})`)
      let trace = []
      let output = T.traverse(value => {
        Stdlib_Array.push(trace, value)
        Stdlib_Dict.set(input, "second", 20)
        Stdlib_Dict.set(input, "added", 30)
        Some(value * 10)
      }, input)
      to_be(
        (Some([("first", 10), ("second", 200)]), [1, 20]),
        expect((Option.Functor.map(Stdlib_Dict.toArray, output), trace)),
        ...
      )
    })
  })

  describe("Foldable.Fold_Map_Plus", () => {
    module WithList = Dict.Foldable.Fold_Map_Plus(List.Plus)
    module WithOption = Dict.Foldable.Fold_Map_Plus(Option.Plus)
    module WithDict = Dict.Foldable.Fold_Map_Plus(Dict.Plus)

    it("returns empty without invoking the callback on empty or inherited-only dicts", () => {
      let calls = ref(0)
      let inherited_only: dict<int> = %raw(`Object.create({inherited: 9})`)
      let list_empty = WithList.fold_map(x => {
        calls := calls.contents + 1
        list{x}
      }, Stdlib_Dict.make())
      let option_inherited = WithOption.fold_map(x => {
        calls := calls.contents + 1
        Some(x)
      }, inherited_only)
      to_be((list{}, None, 0), expect((list_empty, option_inherited, calls.contents)), ...)
    })

    it("preserves own key order across __proto__, multi-element chunks, and large dicts", () => {
      let with_proto: dict<int> = %raw(`Object.setPrototypeOf(JSON.parse('{"__proto__": 1, "b": 2, "a": 3}'), {inherited: 99})`)
      let proto_result = WithList.fold_map(x => list{x, x * 10}, with_proto)
      let large_expected = Stdlib_Array.fromInitializer(~length=3000, i => i)
      let large =
        large_expected
        ->Stdlib_Array.map(i => ("k" ++ Stdlib_Int.toString(i), i))
        ->Stdlib_Dict.fromArray
      let large_result = WithList.fold_map(x => list{x}, large)->Stdlib_List.toArray
      to_be(
        (list{1, 10, 2, 20, 3, 30}, large_expected),
        expect((proto_result, large_result)),
        ...
      )
    })

    it("preserves left-bias for Option.Plus and Dict.Plus", () => {
      let input = dict{"a": 1, "b": 4, "c": 6, "d": 8}
      let first_even = WithOption.fold_map(x => mod(x, 2) == 0 ? Some(x) : None, input)
      let no_even = WithOption.fold_map(x => mod(x, 2) == 0 ? Some(x) : None, dict{"a": 1, "b": 3})
      let dict_result = WithDict.fold_map(
        x => Stdlib_Dict.fromArray([("shared", x), (Stdlib_Int.toString(x), x * 10)]),
        dict{"x": 1, "y": 2, "z": 3},
      )
      to_be(
        (Some(4), None, Some(1), Some(10), Some(20), Some(30)),
        expect((
          first_even,
          no_even,
          Stdlib_Dict.get(dict_result, "shared"),
          Stdlib_Dict.get(dict_result, "1"),
          Stdlib_Dict.get(dict_result, "2"),
          Stdlib_Dict.get(dict_result, "3"),
        )),
        ...
      )
    })
  })
})
