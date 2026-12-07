---
name: verify-dict-laws
description: "Formally verify Bastet_Dict (src/Bastet_Dict.res) Alt, Plus, Functor, Apply, and Traversable laws over arbitrary key sets using Z3, plus real-code checks for branch isolation, __proto__ key preservation, and Plus.empty immutability. Use whenever editing src/Bastet_Dict.res."
---

# Verify `Bastet_Dict` (`Alt`, `Plus`, `Functor`, `Apply`, `Traversable`)

**Property:** For any dictionaries over arbitrary key sets, `Bastet_Dict.merge` (`Alt.alt`) and `Plus.empty` satisfy Alt associativity, Plus identity, Alt distributivity, and Plus annihilation, `Traversable(Array)` produces unaliased per-branch dictionaries, and `map`/`merge`/`traverse` preserve every own key (including `"__proto__"`) without mutating prototypes or shared singletons.

**Harm if broken:** A merge bias or aliasing bug corrupts applicative branches or breaks algebraic laws, an unguarded `dict[key] = value` on `{}` silently drops `"__proto__"` keys from parsed JSON and installs attacker-controlled values onto the result's prototype chain, and mutating the unfrozen `Plus.empty` singleton corrupts every subsequent caller in the process.

## Coverage and sync commit

- **Sync commit:** `505c817` (`docs(agents): add FP style, hierarchy, parity, and verification rules (#32)`)
- **Covered code:**
  - `src/Bastet_Dict.res` — `insert`, `merge`, `Functor.map`, `Apply.apply`, `Alt`, `Plus`, `Foldable` (`fold_right`, `Fold_Map_Plus`), `Traversable` (`traverse`, `build_dict`)
  - `src/Bastet_Dict.res.mjs` — compiled JS for `insert`, `merge`, `map`, `apply`, `Alt`, `Plus`, `Foldable`, `Traversable`
- **Verification artifacts:**
  - `verification/dict-laws/dict_laws.smt2` — Z3 unbounded-key-set proofs of `Alt` associativity, `Plus` identity, `Alt` distributivity, `Plus` annihilation, and `Traversable.traverse` left-to-right value & effect order
  - `verification/dict-laws/verify.mjs` — single runner combining code-to-model sync checks on `src/Bastet_Dict.res.mjs`, Z3 proofs, real-code `Alt`/`Plus`/`Apply`/`Foldable.Fold_Map_Plus`/`Traversable` checks, and `__proto__` / `Plus.empty` checks

## Step 1: Check whether your change touches covered code

Run:

```bash
git diff 505c817 -- src/Bastet_Dict.res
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

- **`[FAIL]` on `Model sync (...)`**: You intentionally changed `insert`, `merge`, `Functor.map`, `Plus.empty`, `Foldable`, or `Traversable` in `src/Bastet_Dict.res` so `src/Bastet_Dict.res.mjs` no longer matches the model. Update `dict_laws.smt2` and the sync regexes in `verify.mjs` to match the new compiled JS, then re-run.
- **`[FAIL]` on `Z3: ...` or `Real code: ...`**: A previously proven law, branch-isolation invariant, `"__proto__"` own-key preservation check, or `Plus.empty` immutability check broke. This is a **real bug** in your change.

Baseline output on commit `505c817`: `16 passed, 0 finding(s), 0 failure(s)` (exit status `0`).

## Step 4: Update the verification when changing `src/Bastet_Dict.res`

If your change intentionally modifies `src/Bastet_Dict.res`:

1. Run `yarn build` and inspect the compiled JS in `src/Bastet_Dict.res.mjs`.
2. Update `verification/dict-laws/dict_laws.smt2` if `merge` or `map` semantics changed.
3. Update the sync checks in `verification/dict-laws/verify.mjs` to match the new compiled JS.
4. Re-run `yarn build && node verification/dict-laws/verify.mjs` and `yarn test`.
5. Only after confirming the SMT model and real-code checks accurately describe the new code, update the **Sync commit** hash at the top of this file, in `dict_laws.smt2`, and in the `git diff` command in Step 1.

## Scope and assumptions

- **Verified exhaustively (Z3):**
  - `Alt` associativity, `Plus` left/right identity, `Alt` distributivity over `Functor.map`, and `Plus` annihilation over **arbitrary (unbounded) key sets** for all string keys (including `"__proto__"`).
  - `Traversable.traverse` reversed-list + `singleton`/`cons` fold preserves left-to-right value & non-commutative Writer effect order for `n = 0..4`.
- **Verified by real-code execution (`verify.mjs`):**
  - `Alt`, `Plus`, and `Apply` associative composition on normal keys.
  - `Traversable(Array/Option/Writer)` branch isolation, empty-dict fresh allocation, and left-to-right Writer effect order.
  - `Foldable.Fold_Map_Plus` own-key order (including `"__proto__"`), inherited-key exclusion, and left-bias.
  - `"__proto__"` own-key preservation without prototype mutation in `insert`, `map`, `merge` (including left precedence on colliding `"__proto__"` keys), and `traverse`.
  - `Plus.empty` immutability (`Object.isFrozen` and `TypeError` on `Bastet_Dict.insert` for normal and `"__proto__"` keys).
- **Not covered:**
  - `Bastet_Dict.Foldable` key-iteration order across JS integer-index keys vs insertion-order string keys.
  - Non-enumerable or symbol-keyed properties on objects cast via `unsafe_from_object`.
