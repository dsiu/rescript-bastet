---
name: verify-list-laws
description: "Formally verify Bastet_List (src/Bastet_List.res) Alt/Plus, Eq, Foldable, Traversable, Functor, Applicative, Monad, Alternative, and Unfoldable laws using Z3 QF_SLIA and real-code replay. Use whenever editing src/Bastet_List.res."
---

# Verify `Bastet_List` Algebraic Laws

**Property:** `Bastet_List` satisfies unbounded `Alt`/`Plus` associativity and identity, unbounded `Eq` equivalence, `Foldable` left/right fold ordering, `Traversable` left-to-right element and effect ordering (despite using `List.reduceReverse`), and `Functor`/`Applicative`/`Monad`/`Alternative` laws.

**Harm if broken:** Swapping `reduceReverse` to `reduce`, flipping callback arguments in `fold_right`, or altering `<*>` operand order in `traverse` silently reverses output lists or non-commutative applicative effects (such as Writer logs or first-error `Result` traversal).

## Coverage and sync commit

- **Sync commit:** `93e5600` (`perf(array): compare Array.Ord elements directly (#11)`)
- **Covered code:**
  - `src/Bastet_List.res` — `flat_map`, `Functor`, `Alt`, `Apply`, `Applicative`, `Monad`, `Plus`, `Alternative`, `Foldable`, `Unfoldable`, `Traversable`, `Eq` (lines 10–152)
  - `src/Bastet_List.res.mjs` — compiled JS
- **Verification artifacts:**
  - `verification/list-laws/list_laws.smt2` — Z3 `QF_SLIA` checks (unbounded sequence proofs + non-commutative fold/traverse order checks)
  - `verification/list-laws/verify.mjs` — single runner combining code-to-model sync checks, Z3 checks, and real-code replay

## Step 1: Check whether your change touches covered code

Run:

```bash
git diff 93e5600 -- src/Bastet_List.res
```

If that diff is empty and your working tree has no unstaged edits to `src/Bastet_List.res`, this check does not need to be re-run. If it is non-empty, proceed to Step 2.

## Step 2: Run the verification

Requires Node.js (repo toolchain) and Z3 (`brew install z3` on macOS, `apt install z3` on Debian/Ubuntu; verified with Z3 5.4.1).

```bash
yarn build && node verification/list-laws/verify.mjs
```

Runtime is ~0.2 seconds for `verify.mjs` (plus `yarn build`).

## Step 3: Interpret the output

Every line is tagged `[PASS]` or `[FAIL]`:

- **`[FAIL]` on `Model sync (...)`**: You changed `Alt`/`Plus`, `Foldable.fold_right`, `Traversable.traverse`, or `Eq` in `src/Bastet_List.res` without updating `list_laws.smt2` and `verify.mjs`. Update the SMT model and sync regexes to match the new compiled JS, then re-run.
- **`[FAIL]` on `Z3: ...` or `Real code: ...`**: A proven algebraic or ordering invariant broke. Trace the counterexample against `src/Bastet_List.res.mjs`. This is a **real bug**.

Baseline output on commit `93e5600`: `11 passed, 0 finding(s), 0 failure(s)` (exit status `0`).

## Step 4: Update the verification when changing `src/Bastet_List.res`

1. Run `yarn build` and inspect the compiled JS in `src/Bastet_List.res.mjs`.
2. Update `verification/list-laws/list_laws.smt2` and sync regexes in `verification/list-laws/verify.mjs` to match.
3. Re-run `yarn build && node verification/list-laws/verify.mjs` and `yarn test`.
4. Update the **Sync commit** hash at the top of this file, in `list_laws.smt2`, and in the `git diff` command in Step 1.

## Scope and assumptions

- **Verified exhaustively (Z3 `QF_SLIA`):**
  - `List.Alt` / `List.Plus` associativity and identity over unbounded `Seq Int`.
  - `List.Eq` equivalence relation over unbounded `Seq Int`.
  - `List.Foldable` left/right fold order duality on 3-element symbolic lists.
  - `List.Traversable.traverse` left-to-right element & effect order under `reduceReverse`.
- **Verified by real-code execution (`verify.mjs`):**
  - `Functor`, `Applicative`, `Monad`, `Alternative`, `Foldable`, `Unfoldable`, and `Traversable` (over `Option.Applicative` and non-commutative `Tuple.Applicative(String.Monoid)`).
- **Not covered:**
  - Stack safety of `Unfoldable.unfold` (recursive, non-tail-recursive) on very large lists.
  - `List.Show` formatting.
