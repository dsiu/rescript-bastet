---
name: verify-default-dual-endo
description: "Formally verify Bastet_Default, Bastet_Dual, Bastet_Endo, and Bastet_Function (Dual.Monoid, Endo.Monoid, Function.Category/Profunctor, Default.Fold, Default.Fold_Map, Default.Sequence/Traverse) using Z3 and real-code replay. Use whenever editing src/Bastet_Default.res, src/Bastet_Dual.res, src/Bastet_Endo.res, or src/Bastet_Function.res."
---

# Verify `Bastet_Default`, `Bastet_Dual`, `Bastet_Endo`, and `Bastet_Function`

**Property:** `Dual.Monoid` reverses append while preserving associativity, identity, and involution; `Endo.Monoid` and `Function.Category`/`Profunctor` satisfy composition laws; and `Bastet_Default.Fold` (`fold_left_default` via `Dual(Endo)` + `flip`, `fold_right_default` via `Endo`) and `Fold_Map` (`fold_map_default_left` vs `fold_map_default_right`) agree with direct folds for arbitrary non-commutative operations.

**Harm if broken:** A sign/order bug in `Dual.append`, `Endo.append`, or `Default.Fold` silently reverses fold accumulation order across every `Foldable` instance that delegates to `Bastet_Default` (`Array`, `List`, `Dict`, etc.).

## Coverage and sync commit

- **Sync commit:** `505c817` (`docs(agents): add FP style, hierarchy, parity, and verification rules (#32)`)
- **Covered code:**
  - `src/Bastet_Default.res` — `Fold_Map`, `Fold_Map_Any`, `Fold_Map_Plus`, `Fold`, `Sequence`, `Traverse`
  - `src/Bastet_Dual.res` — `Magma`, `Semigroup`, `Monoid`, `Magma_Any`, `Semigroup_Any`, `Monoid_Any`
  - `src/Bastet_Endo.res` — `Magma`, `Semigroup`, `Monoid`
  - `src/Bastet_Function.res` — `flip`, `Category`, `Profunctor`, `Contravariant`, `Bicontravariant`
- **Verification artifacts:**
  - `verification/default-dual-endo/default_dual_endo.smt2` — Z3 (`ALL`: `QF_UFLIA` + `Seq Int`) checks
  - `verification/default-dual-endo/verify.mjs` — single runner combining code-to-model sync checks, Z3 checks, and real-code replay

## Step 1: Check whether your change touches covered code

Run:

```bash
git diff 505c817 -- src/Bastet_Default.res src/Bastet_Dual.res src/Bastet_Endo.res src/Bastet_Function.res
```

If that diff is empty and your working tree has no unstaged edits to those files, this check does not need to be re-run. If it is non-empty, proceed to Step 2.

## Step 2: Run the verification

Requires Node.js (repo toolchain) and Z3 (`brew install z3` on macOS, `apt install z3` on Debian/Ubuntu; verified with Z3 5.4.1).

```bash
yarn build && node verification/default-dual-endo/verify.mjs
```

Runtime is ~0.05 seconds for `verify.mjs` (plus `yarn build`).

## Step 3: Interpret the output

Every line is tagged `[PASS]` or `[FAIL]`:

- **`[FAIL]` on `Model sync (...)`**: One of the four covered modules changed without updating `default_dual_endo.smt2` and `verify.mjs`. Update the SMT model and sync regexes to match the new compiled JS, then re-run.
- **`[FAIL]` on `Z3: ...` or `Real code: ...`**: A proven fold-duality, monoid, or composition invariant broke. Trace the counterexample against the compiled `.res.mjs`. This is a **real bug**.

Baseline output on commit `505c817`: `12 passed, 0 finding(s), 0 failure(s)` (exit status `0`).

## Step 4: Update the verification when changing covered files

1. Run `yarn build` and inspect the compiled `.res.mjs` files.
2. Update `verification/default-dual-endo/default_dual_endo.smt2` and sync regexes in `verification/default-dual-endo/verify.mjs` to match.
3. Re-run `yarn build && node verification/default-dual-endo/verify.mjs` and `yarn test`.
4. Update the **Sync commit** hash at the top of this file, in `default_dual_endo.smt2`, and in the `git diff` command in Step 1.

## Scope and assumptions

- **Verified exhaustively (Z3):**
  - `Dual.Monoid` associativity, identity, and involution over unbounded non-commutative `Seq Int`.
  - `Endo.Monoid` & `Function.Category`/`Profunctor`/`Contravariant` composition laws for arbitrary uninterpreted `Int -> Int` functions.
  - `Default.Fold.fold_left_default` and `fold_right_default` equivalence to direct folds for arbitrary uninterpreted binary `step: (Int, Int) -> Int` on 3-element sequences.
  - `Default.Fold_Map` and `Default.Fold_Map_Plus` left/right equivalence over non-commutative `Seq Int` and left-biased `Option.Plus`.
- **Verified by real-code execution (`verify.mjs`):**
  - `Default.Fold`, `Default.Fold_Map`, `Default.Sequence`, `Default.Traverse`, `Dual.Monoid`, `Endo.Monoid`, and `Function.Profunctor` on non-commutative `String` operations.
- **Not covered:**
  - `Dual.Monad` / `Dual.Traversable` (trivial newtype wrappers).
