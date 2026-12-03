![Bastet](https://raw.githubusercontent.com/Risto-Stevcev/bs-abstract/native-compat/bastet.jpg)

[![npm](https://img.shields.io/npm/v/bs-bastet.svg)](https://npmjs.org/bs-bastet)
[![Build Status](https://img.shields.io/github/workflow/status/Risto-Stevcev/bastet/Main%20workflow)](https://github.com/Risto-Stevcev/bastet/actions/workflows/workflow.yml)
[![Coverage Status](https://coveralls.io/repos/github/Risto-Stevcev/bastet/badge.svg)](https://coveralls.io/github/Risto-Stevcev/bastet)
[![Release](https://img.shields.io/github/v/tag/Risto-Stevcev/bastet)](https://github.com/Risto-Stevcev/bastet/releases)

A ReasonML/OCaml library for category theory and abstract algebra.

## Documentation

See [documentation][1]

`Bastet.Dict.merge(left, right)` returns a fresh dictionary of own enumerable
string keys (including `"__proto__"` as an own data property without mutating
prototypes), with `left` winning on duplicate keys. Like map and folds, it
ignores inherited properties and symbol keys. `Bastet.Dict.Plus.empty` is a
frozen empty dictionary.

`Bastet.Dict.Traversable` returns a fresh dictionary for each result of a
branching applicative, such as `Bastet.List.Applicative`. Unlike upstream Bastet,
the v12 port does not overwrite earlier results when later branches run.
`Bastet.Dict.insert` still mutates its input (preserving `"__proto__"` as an
own data property).

### Migrate `JsArray` and `JsFloat` to ReScript v12

| Before | ReScript v12 |
| --- | --- |
| `Bastet.JsArray` or `Bastet.JsArray.A` | `Bastet.Array` |
| `Bastet.JsFloat` | `Bastet.Float` |

Use `Bastet.Array` directly. There is no public `Bastet.Array.A`. For sparse
JavaScript arrays, `Bastet.Array.Functor.map` skips holes and preserves them in
the result, like the original `JsArray.map`. The original core `Array.map`
visited those slots.

`Bastet.Float.Show.show(1.0)` returns `"1"`, like the original `JsFloat.Show`.
The original core `Float.Show` returned `"1."`. Update any snapshots or string
comparisons that relied on the original core formatting.

### `Result.Medial_Magma` removed

Unlike upstream Bastet, `Bastet.Result` does not expose `Medial_Magma` or
`MEDIAL_MAGMA_F`. Because `Result.Magma.append` ignores `Error` when paired
with `Ok`, mixing `Error` and `Ok` reorders operands and violates
bicommutativity for any non-commutative medial magma (such as
`Bastet.Int.Subtractive.Medial_Magma`). Use `Bastet.Result.Semigroup` for
associative combination of `Ok` values, matching `Bastet.Option` and common
FP ecosystems (`Haskell`, `PureScript`, `Cats`, `fp-ts`).

### `Result.Many_Valued_Logic` algebras

`Bastet.Result.Many_Valued_Logic.Heyting_Algebra`, `Involutive_Heyting_Algebra`,
and `Boolean_Algebra` use `Quasireflexive_Eq` and `Quasireflexive_Ord`, which
compare only the outer `Error`/`Ok` tag. `not` checks endpoints via
`Ok.eq`/`Error.eq` and flips any intermediate `Ok(_)` value to
`Error(Error.bottom)` and any intermediate `Error(_)` value to `Ok(Ok.top)`, so
Heyting residuation, pseudocomplement, involution, and excluded middle hold
under `Quasireflexive_Eq`/`Quasireflexive_Ord` for sub-algebras of any size
(including nested `Many_Valued_Logic` instances). Under strict structural
equality (`==`), `Bounded_Distributive_Lattice` and `pseudocomplement` hold
generally, while `excluded_middle` (for any non-trivial `Ok`) and `involution`
(when a sub-algebra has values strictly between `bottom` and `top`) hold only up
to `Quasireflexive_Eq`.

### `Option.Quasigroup` and `Option.Loop` removed

Unlike upstream Bastet, `Bastet.Option` does not expose `Quasigroup`, `Loop`,
`QUASIGROUP_F`, or `LOOP_F`, and `Bastet.Functors.OptionF` omits the
corresponding `Quasigroup` instantiations (`Int.Additive.Quasigroup`,
`Int.Multiplicative.Quasigroup`, `Int.Subtractive`,
`Float.Additive.Quasigroup`, `Float.Multiplicative.Quasigroup`,
`Float.Subtractive`, and `Float.Divisive`).

- **Decision (algebra / category theory):** `Option` (`S -> S + 1`) freely
  adjoins `None` as a fresh unit element, which is the standard left adjoint
  lifting a `Semigroup` to a `Monoid`. It cannot lift a `Quasigroup` or `Loop`
  because any inner quasigroup with an identity or neutral pair `a <:> e = a`
  (such as `Bastet.Int.Additive` or `Bastet.Int.Subtractive` with `0`, and
  every non-empty `Loop`) violates cancellativity:
  `Some(a) <:> Some(e) == Some(a) == Some(a) <:> None` while `Some(e) != None`.
  This matches `Result.Medial_Magma` and common FP ecosystems (`Haskell`,
  `PureScript`, `Cats`, `fp-ts`), which provide `Monoid` for `Option`/`Maybe`
  but omit `Quasigroup`/`Loop`.
- **Implication & migration:** This is a breaking API removal relative to
  upstream Bastet. Callers combining `option<'a>` values should use
  `Bastet.Option.Semigroup` or `Bastet.Option.Monoid` (and
  `Bastet.Functors.OptionF.*.Semigroup` / `Monoid`) instead; callers that need
  cancellative/invertible operations should operate on the unwrapped inner
  quasigroup/loop directly.

### Date addition and ordering

`Bastet.Date` adds timestamps as milliseconds since the Unix epoch. If a sum
falls outside JavaScript's inclusive range of ±8,640,000,000,000,000 ms,
the result is an invalid date. The addition laws apply only when every
intermediate and final sum in both groupings is representable. A representable
final sum alone does not guarantee associativity if one grouping overflows
earlier.

`Bastet.Date.Ord` orders invalid dates after valid dates. Two invalid dates
compare equal, including under `Bastet.Date.Eq`. Valid dates still compare
by their timestamps.

### Float ordering, bounds, and approximate equality

`Bastet.Float.Ord` delegates to ReScript's `Float.compare`, defining a total
order over all IEEE-754 floats with `NaN` ordered before all non-`NaN` values
(including `-Infinity`). Two `NaN` values compare equal under both
`Bastet.Float.Ord` and `Bastet.Float.Eq`; `-0.0` and `+0.0` also compare equal.
(Note: `Bastet.Date.Ord` orders invalid dates greatest.)

`Bastet.Float.Bounded` brackets all finite floats with
`bottom = -.Float.Constants.maxValue` (`-Number.MAX_VALUE`) and
`top = Float.Constants.maxValue` (`Number.MAX_VALUE`). Non-finite floats
(`-Infinity`, `+Infinity`, `NaN`) fall outside these finite bounds.

`Bastet.Float.approximately_equal(~tolerance, a, b)` returns `false` when
`tolerance < 0.0` or any argument is `NaN`, and returns `true` for equal
infinities (`+Infinity` with `+Infinity`, `-Infinity` with `-Infinity`) whenever
`tolerance >= 0.0`.

### `Int.Euclidean_Ring` 32-bit `min_int` boundary

`Bastet.Int.Euclidean_Ring.degree` returns `|a|` for signed 32-bit integers
other than `min_int` (`-2147483648`), and clamps `degree(min_int)` to `max_int`
(`2147483647`) so `degree(a) >= 0` holds for all `2^32` signed 32-bit `int`
values.

Because a 32-bit `degree: int => int` cannot strictly separate `|min_int| = 2^31`
from `max_int = 2^31 - 1`, `Euclidean_Ring.remainder` (`r == 0 || degree(r) < degree(b)`)
holds for every non-zero divisor `b != min_int` and for `b == min_int` whenever
`|a| != max_int`. At the two 32-bit saturation boundary pairs
`(2147483647, -2147483648)` and `(-2147483647, -2147483648)`, `r == a` and
`degree(r) == degree(b) == max_int`.

### Equality and ordering comparators

Custom `EQ.eq` and `ORD.compare` implementations must be pure. They must not
mutate their inputs or other state, or depend on changing external state.
ReScript does not enforce this. `Array.Eq` and `Array.Ord` compare equal-length
arrays directly and stop at the first mismatch. Do not rely on them to snapshot
either array or run every JavaScript getter or comparator call.

### `Functions.Foldable.Monoid.intercalate_map`

`Bastet.Functions.Foldable(F).Monoid(M)` exposes
`intercalate_map(~separator, f, xs)` next to `intercalate(~separator, xs)`. It
fuses mapping `f` and inserting `separator` into one left fold over `F`, so
callers such as `Bastet.Array.Show` and `Bastet.List.Show` avoid allocating an
intermediate mapped collection.

This combinator lives at the intersection of `Foldable` and `Monoid` (not on
`Monoid` alone), mirroring `Semigroup.surround_map` and `Semigroup.surround` in
the same module and matching standard FP libraries: PureScript
`Data.Foldable.intercalate` and `Data.Semigroup.Foldable.intercalateMap`,
Haskell `Data.List.intercalate`, `text-builder` `intercalateMap`, and
`semigroupoids` `intercalateMap1`, Scala Cats `Foldable.intercalate`, and
`fp-ts` `Foldable.intercalate`.

### Promise application

`Bastet.Promise.Apply.apply` observes both input promises immediately. It
applies the function after both fulfill, or rejects on the first input
rejection without waiting for the other input.

### `ppx_let` in ReScript v12

`Bastet.PPX_Let.Make` exposes `Let_syntax.bind`, `map`, and `both` for direct
calls. This does not imply preprocessor compatibility. In a standalone
consumer, ReScript 12.3.1 emits a binary AST that Jane Street `ppx_let` v0.17.0
rejects (`Caml1999M022`). That driver also generates a labeled `~f` argument
for `bind`, while Bastet's `bind` takes its callback positionally.

To reproduce both failures and run the direct-call control, install the
repository's JavaScript dependencies and pass the v0.17.0 driver to
`bash __tests__/probe-ppx-let.sh /absolute/path/to/ppx_let/ppx.exe`.
The probe builds a temporary consumer against the committed Bastet source.

`Verify.Quasigroup.cancellative` checks cancellation, which does not establish
that division has a solution for every pair. The interface exposes only the
binary operation. `Verify.Medial_Quasigroup.bicommutativity` checks the medial
law separately.

For function-valued laws, pass an output comparison on sample inputs to
`Verify.Semigroupoid.associativity_with` or `Verify.Category.identity_with`.
The default variants use structural equality, which cannot compare closures.

### Translated documentation tests

The documentation suites run ReScript translations of the upstream OCaml
examples. To detect edits to the source Markdown before updating the
translations, run `bash __tests__/check-upstream-examples.sh /path/to/upstream-bastet`.
Pass an optional revision to check a committed snapshot instead of the upstream
working tree. The check lists changed files relative to the translation baseline
and does not require network access.

### Collection benchmarks

Run `yarn bench` to measure dense Array and List `flat_map` and `apply`, and
Array `flat_map` with holes in both the input and the returned chunks. The sizes
count input elements for `flat_map` and functions for `apply`. Each `apply`
case uses eight values. The `Array.Eq`, `Array.Ord`, and `List.Eq` cases cover
equal inputs, first and last element mismatches, and lengths that differ by one.
Their sizes count the elements in the first input.

The `Array.traverse` cases measure `Bastet.Functors.ArrayF.Option.Traversable`
and `Bastet.Functors.ArrayF.List.Traversable`, and the `Array.Traversable`,
`List.Traversable`, and `Dict.Traversable` cases measure generic
`Bastet.Array.Traversable`, `Bastet.List.Traversable`, and
`Bastet.Dict.Traversable` with `Option.Applicative` and `List.Applicative`. The
`Option` case succeeds. The `List` case has four two-way choices and one choice
per remaining element, so every input size produces exactly 16 ordered results.

The `Dict.apply` cases vary the number of input keys independently of the
number of functions. Every function sees the same keys, and the first
function's results win. The size column counts input keys.

The `Array.Unfoldable.unfold` and `List.Unfoldable.unfold` cases unfold
consecutive integers from `0` up to the reported output size.

The `Array.Fold_Map_Plus List`, `List.Fold_Map_Plus List`, and
`Dict.Fold_Map_Plus List` cases map each element to a four-element list through
`Bastet.Functors.ArrayF.List.Fold_Map_Plus`,
`Bastet.Functors.ListF.List.Fold_Map_Plus`, and
`Bastet.Dict.Foldable.Fold_Map_Plus(Bastet.List.Plus)`. Their sizes count input
elements.

The `Array.Show` and `List.Show` cases format integer collections with
`Bastet.Int.Show`, including sparse arrays with every fourth index populated.
The `Functions.intercalate` cases join string arrays and lists through
`Bastet.Functions.Foldable` with `Bastet.String.Monoid`.

To compare against another revision, build it in a separate checkout with the
same Node version and dependencies. Then run `yarn bench /path/to/checkout/src`.
Use `e34ab1e` as the baseline for Array and List `flat_map` and `apply`,
`69ef7d6` for `List.Eq`, `e053289` for `Array.traverse`, `cd80e08` for
`Dict.apply`, `865251b` for `Array.Eq`, `17b9a6a` for generic
`Array.Traversable`, `648038e` for `Array.Ord`, `821c659` for
`Array.Unfoldable.unfold` and `List.Unfoldable.unfold`, `24f9e9a` for
`Array.Fold_Map_Plus List`, `List.Fold_Map_Plus List`, and
`Dict.Fold_Map_Plus List`, `4571536` for `Array.Show`, `List.Show`, and
`Functions.intercalate`, and `1c2a60a` for `List.Traversable` and
`Dict.Traversable`.

The command warms up each implementation, alternates baseline and current
samples, and checks output values, order, and holes outside the timed interval.
It reports the median and range in milliseconds per call over seven samples.
These are local measurements, not CI timing assertions.

## Installation

### Bucklescript/ReasonML

Install the project:

```
yarn install bs-bastet --save
```

And add the dependency to your bs-dependencies in `bsconfig.json`:

```json
"bs-dependencies": [
  "bs-bastet"
]
```

The project will be available under the `Bastet` namespace

### Native

Install the project:

```
opam install bastet
```


## Examples

```ocaml
# #require "bastet";;
# open Bastet;;
# module T = Functors.ListF.Option.Traversable;;
module T = Bastet.Functors.ListF.Option.Traversable

# T.sequence [Some "foo"; Some "bar"];;
- : string list option = Some ["foo"; "bar"]

# Functors.ListF.Int.Show.show [1; 1; 2; 3; 5; 8];;
- : string = "[1, 1, 2, 3, 5, 8]"
```

## Suggested Usage

### Use kliesli composition

The monadic equivalent of the `|>` operator is `flat_map` (`>>=`). Both are very useful for writing
code that's easy to reason about as data all flows in one direction.

However, function composition (`>.`) and kliesli composition for monads (`>=>`) are often underused
in code. Composing functions and monads monoidally like this in a concatenative style can make a
codebase easier to read and can also prevent devs on the team from duplicating code.

Consider a typical use case. Often in a codebase you have something that fetches a value that may or
may not exist (`'a option`).  Splitting out this code into smaller functions and combining (and
reusing) them with composition leads a lean code style:

```ocaml
# let ((>=>)) = Option.Infix.((>=>));;
val ( >=> ) : ('a -> 'b option) -> ('b -> 'c option) -> 'a -> 'c option =
  <fun>

# type form = { name: string; address: string option };;
type form = { name : string; address : string option; }

# let get_form () =
  (* Assume some side effect got the form here *)
  Some { name = "Foo"; address = Some "123 Bar St." };;
val get_form : unit -> form option = <fun>

# let get_address form = form.address;;
val get_address : form -> string option = <fun>

# let get_form_address = get_form >=> get_address;;
val get_form_address : unit -> string option = <fun>

# get_form_address ();;
- : string option = Some "123 Bar St."
```

### Instantiated Functors

For interfaces based on functors, use already instantiated functors if available to avoid the extra
boilerplate:

```ocaml
# Functors.ArrayF.Int.Additive.Fold_Map.fold_map
- : ('a -> int) -> 'a array -> int = <fun>
```

### Don't Overuse Infix

Don't overuse infix operators. If the code is combinatorial it can make it more readable, but in a
lot of cases the prefix operators are simpler and easier to read. If you do use infix operators,
prefer local opens over global opens to avoid polluting the toplevel:

```ocaml
# let trim_all strings =
  let open List.Infix in
  StringLabels.trim <$> strings;;
val trim_all : string list -> string list = <fun>

# trim_all ["foo "; "bar"; "   baz"];;
- : string list = ["foo"; "bar"; "baz"]
```

### Use Abbreviated Modules

Abbreviated modules can make code both terser and easier to read in some situations, like for
example where two different semigroups are used in the same function and infix operators can't be
used:

```ocaml
# type game = { score: int; disqualified: bool };;
type game = { score : int; disqualified : bool; }

# let total_score a b =
  let module I = Int.Additive.Semigroup in
  let module B = Bool.Disjunctive.Semigroup in
  { score = I.append a.score b.score; disqualified = B.append a.disqualified b.disqualified };;
val total_score : game -> game -> game = <fun>

# let result =
  let game_1 = { score = 4; disqualified = false }
  and game_2 = { score = 2; disqualified = true }
  in
  total_score game_1 game_2;;
val result : game = {score = 6; disqualified = true}
```


## License

See [LICENSE][2]


[1]: https://risto-stevcev.github.io/bastet
[2]: https://github.com/Risto-Stevcev/bastet/blob/master/LICENSE
