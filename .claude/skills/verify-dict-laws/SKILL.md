---
name: verify-dict-laws
description: "Formally verify Bastet_Dict (src/Bastet_Dict.res) Alt, Plus, Functor, Apply, and Traversable laws over arbitrary key sets using Z3, plus real-code checks for branch isolation, __proto__ key preservation, and Plus.empty immutability. Use whenever editing src/Bastet_Dict.res."
---

# Verify `Bastet_Dict` (`Alt`, `Plus`, `Functor`, `Apply`, `Traversable`)

**Property:** For any dictionaries over arbitrary key sets, `Bastet_Dict.merge` (`Alt.alt`) and `Plus.empty` satisfy Alt associativity, Plus identity, Alt distributivity, and Plus annihilation, `Traversable(Array)` produces unaliased per-branch dictionaries, and `map`/`merge`/`traverse` preserve every own key (including `"__proto__"`) without mutating prototypes or shared singletons.

**Harm if broken:** A merge bias or aliasing bug corrupts applicative branches or breaks algebraic laws, an unguarded `dict[key] = value` on `{}` silently drops `"__proto__"` keys from parsed JSON and installs attacker-controlled values onto the result's prototype chain, and mutating the unfrozen `Plus.empty` singleton corrupts every subsequent caller in the process.

## Coverage and sync commit

- **Sync commit:** `93e5600` (`perf(array): compare Array.Ord elements directly (#11)`)
- **Covered code:**
  - `src/Bastet_Dict.res` — `insert` (lines 18–21), `merge` (lines 23–27), `Functor.map` (lines 32–42), `Apply.apply` (lines 44–49), `Alt` (lines 51–55), `Plus` (lines 57–61), `Traversable` (lines 111–147)
  - `src/Bastet_Dict.res.mjs` — compiled JS for `insert`, `merge`, `map`, `apply`, `Alt`, `Plus`, `Traversable` (lines 19–62, 106–127)
- **Verification artifacts:**
  - `verification/dict-laws/dict_laws.smt2` — Z3 unbounded-key-set proofs of `Alt` associativity, `Plus` identity, `Alt` distributivity, and `Plus` annihilation
  - `verification/dict-laws/verify.mjs` — single runner combining code-to-model sync checks on `src/Bastet_Dict.res.mjs`, Z3 proofs, real-code `Alt`/`Plus`/`Apply`/`Traversable` checks, and `__proto__` / `Plus.empty` checks

## Step 1: Check whether your change touches covered code

Run:

```bash
git diff 93e5600 -- src/Bastet_Dict.res
```

If that diff is empty and your working tree has no unstaged edits to `src/Bastet_Dict.res`, this check does not need to be re-run. If it is non-empty, proceed to Step 2.

## Step 2: Run the verification

Requires Node.js (repo toolchain) and Z3 (`brew install z3` on macOS, `apt install z3` on Debian/Ubuntu; verified with Z3 5.4.1).

```bash
yarn build && node verification/dict-laws/verify.mjs
```

Runtime is ~0.07 seconds for `verify.mjs` (plus `yarn build`).

## Step 3: Interpret the output (real bug vs modeling error vs known findings)

Every line is tagged `[PASS]`, `[FINDING]`, or `[FAIL]`:

- **`[FAIL]` on `Model sync (...)`**: You intentionally changed `insert`, `merge`, `Functor.map`, or `Plus.empty` in `src/Bastet_Dict.res` so `src/Bastet_Dict.res.mjs` no longer matches the model. Update `dict_laws.smt2` and the sync regexes in `verify.mjs` to match the new compiled JS, then re-run.
- **`[FAIL]` on `Z3: ...` or `Real code: Alt/Plus/Apply...` or `Real code: Traversable...`**: A previously proven law or branch-isolation invariant broke. This is a **real bug** in your change.
- **`[FINDING]` on `__proto__` and `Plus.empty`**: Two **known real findings** at commit `93e5600`:
  1. **`__proto__` own key dropped and installed as prototype:** `Dict.make()` compiles to `{}` (inheriting `Object.prototype`), and `Dict.set(dict, key, value)` compiles to `dict[key] = value`. For `JSON.parse('{"__proto__":{"leaked":1},"a":2}')`, `Functor.map`, `Alt.alt` (`merge`), and `Traversable.traverse` drop the `"__proto__"` own property and set the returned object's prototype to `{leaked: 1}` (so `result.leaked === 1`).
  2. **`Plus.empty` is a shared mutable `{}` singleton:** `Object.isFrozen(Bastet_Dict.Plus.empty)` is `false`; calling the exported `Bastet_Dict.insert(k, v, Bastet_Dict.Plus.empty)` mutates `Plus.empty` globally for all future callers.

  Because of these two findings, `verify.mjs` exits with status `1` on commit `93e5600` with `10 passed, 2 finding(s), 0 failure(s)`.

## Step 4: Update the verification when changing `src/Bastet_Dict.res`

If your change intentionally modifies `src/Bastet_Dict.res`:

1. Run `yarn build` and inspect the compiled JS in `src/Bastet_Dict.res.mjs`.
2. Update `verification/dict-laws/dict_laws.smt2` if `merge` or `map` semantics changed.
3. Update the sync checks in `verification/dict-laws/verify.mjs` to match the new compiled JS.
4. Re-run `yarn build && node verification/dict-laws/verify.mjs` and `yarn test`.
5. Only after confirming the SMT model and real-code checks accurately describe the new code, update the **Sync commit** hash at the top of this file, in `dict_laws.smt2`, and in the `git diff` command in Step 1.

## Scope and assumptions

- **Verified exhaustively (Z3):**
  - `Alt` associativity, `Plus` left/right identity, `Alt` distributivity over `Functor.map`, and `Plus` annihilation over **arbitrary (unbounded) key sets** for normal non-prototype-setter keys.
- **Verified by real-code execution (`verify.mjs`):**
  - `Alt`, `Plus`, and `Apply` associative composition on normal keys.
  - `Traversable(Array)` branch isolation (4 distinct, unaliased dict objects for a 2-key × 2-branch traversal) and `Traversable(Option)`.
  - `"__proto__"` own-key preservation / prototype-leak check (exposes Finding 1) and `Plus.empty` mutability check (exposes Finding 2).
- **Not covered:**
  - `Bastet_Dict.Foldable` key-iteration order across JS integer-index keys vs insertion-order string keys.
  - Non-enumerable or symbol-keyed properties on objects cast via `unsafe_from_object`.
