---
name: verify-bool-string-result-core
description: "Formally verify Bastet_Bool, Bastet_String, and Bastet_Result core functors (outside Many_Valued_Logic) using Z3 and real-code replay. Use whenever editing src/Bastet_Bool.res, src/Bastet_String.res, or non-Many_Valued_Logic functors in src/Bastet_Result.res."
---

# Verify `Bastet_Bool`, `Bastet_String`, and `Bastet_Result` Core

**Property:** `Bastet_Bool` satisfies `Conjunctive`/`Disjunctive` monoid and medial magma, `Bounded`, `Heyting_Algebra`, `Involutive_Heyting_Algebra`, and `Boolean_Algebra` laws; `Bastet_String` satisfies unbounded `Monoid`, `Semigroup`, `Quasigroup` cancellativity, and `Loop` laws; and `Bastet_Result` core functors satisfy `Ord`/`Bounded`, `Semigroup`, `Alt`, `Monad`, `Extend`, `Bitraversable`, `note`/`hush`, and `Medial_Magma` laws.

**Harm if broken:** Incorrect boolean implication/negation breaks every downstream Heyting algebra (including `Bastet_Result.Many_Valued_Logic`); broken `Result.Ord`/`Semigroup`/`Alt`/`Medial_Magma` silently violates ordering, associativity, or bicommutativity.

## Coverage and sync commit

- **Sync commit:** `93e5600` (`perf(array): compare Array.Ord elements directly (#11)`)
- **Covered code:**
  - `src/Bastet_Bool.res` — `Conjunctive`, `Disjunctive`, `Eq`, `Ord`, `Bounded`, `Lattice`, `Heyting_Algebra`, `Involutive_Heyting_Algebra`, `Boolean_Algebra`
  - `src/Bastet_String.res` — `Magma`, `Semigroup`, `Monoid`, `Quasigroup`, `Loop`, `Eq`, `Ord`
  - `src/Bastet_Result.res` — `Magma`, `Medial_Magma`, `Semigroup`, `Functor`, `Bifunctor`, `Apply`, `Applicative`, `Monad`, `Alt`, `Extend`, `Eq`, `Ord`, `Bounded`, `Foldable`, `Bifoldable`, `Traversable`, `Bitraversable`, `note`, `hush` (lines 10–172, 324–471; `Many_Valued_Logic` is covered separately by `verify-result-heyting-algebra`)
- **Verification artifacts:**
  - `verification/bool-string-result-core/laws.smt2` — Z3 (`ALL`: `QF_SLIA` + `Bool`) checks
  - `verification/bool-string-result-core/verify.mjs` — single runner combining code-to-model sync checks, Z3 checks, and real-code replay

## Step 1: Check whether your change touches covered code

Run:

```bash
git diff 93e5600 -- src/Bastet_Bool.res src/Bastet_String.res src/Bastet_Result.res
```

If that diff is empty and your working tree has no unstaged edits to those files, this check does not need to be re-run. If it is non-empty, proceed to Step 2.

## Step 2: Run the verification

Requires Node.js (repo toolchain) and Z3 (`brew install z3` on macOS, `apt install z3` on Debian/Ubuntu; verified with Z3 5.4.1).

```bash
yarn build && node verification/bool-string-result-core/verify.mjs
```

Runtime is ~0.13 seconds for `verify.mjs` (plus `yarn build`).

## Step 3: Interpret the output (real bug vs modeling error vs known findings)

Every line is tagged `[PASS]`, `[FINDING]`, or `[FAIL]`:

- **`[FAIL]` on `Model sync (...)`**: One of the covered modules changed without updating `laws.smt2` and `verify.mjs`. Update the SMT model and sync regexes to match the new compiled JS, then re-run.
- **`[FAIL]` on `Z3: ...` or `Real code: ...`**: A previously proven law broke. Trace the counterexample against the compiled `.res.mjs`. This is a **real bug**.
- **`[FINDING]` on `Result.Medial_Magma`**: **Known real bug** at commit `93e5600`. `Bastet_Result.Medial_Magma` (`src/Bastet_Result.res:63`) reuses `Result.Magma.append` (which drops `Error` when paired with `Ok` and otherwise combines `Ok`/`Ok` via `M.append`). Mixing `Error` and `Ok` across `(a <:> b) <:> (c <:> d)` vs `(a <:> c) <:> (b <:> d)` swaps the operand order passed to `M.append`, violating bicommutativity for any non-commutative medial magma `M` — including the library's own `Bastet_Int.Subtractive.Medial_Magma` (reproduces directly on `(Error(0), Ok(1), Ok(2), Error(0))`: `Ok(-1) !== Ok(1)`). Furthermore, `MEDIAL_MAGMA_F` accepts any `M: MAGMA` rather than requiring `M: MEDIAL_MAGMA`.

  Because of this finding, `verify.mjs` exits with status `1` on commit `93e5600` with `10 passed, 1 finding(s), 0 failure(s)`.

## Step 4: Update the verification when changing covered files

1. Run `yarn build` and inspect the compiled `.res.mjs` files.
2. Update `verification/bool-string-result-core/laws.smt2` and sync regexes in `verification/bool-string-result-core/verify.mjs` to match.
3. Re-run `yarn build && node verification/bool-string-result-core/verify.mjs` and `yarn test`.
4. Update the **Sync commit** hash at the top of this file, in `laws.smt2`, and in the `git diff` command in Step 1.

## Scope and assumptions

- **Verified exhaustively (Z3):**
  - `Bastet_Bool` `Conjunctive`/`Disjunctive` Monoids & Medial_Magma, `Bounded`, `Heyting_Algebra`, `Involutive_Heyting_Algebra`, and `Boolean_Algebra`.
  - `Bastet_String` `Monoid`, `Semigroup`, `Quasigroup` cancellativity, and `Loop` over unbounded strings.
  - `Bastet_Result` `Ord`/`Bounded`, `Semigroup` (over non-commutative `Seq Int`), `Alt`, and `Medial_Magma` (exposes Finding 1).
- **Verified by real-code execution (`verify.mjs`):**
  - Exhaustive `Bastet_Bool` algebras, `Bastet_Result` `Monad`/`Extend`/`Alt`/`Bitraversable`/`note`/`hush`, and verbatim reproduction of the `Result.Medial_Magma` finding on `Bastet_Int.Subtractive.Medial_Magma`.
- **Not covered:**
  - `Bastet_Result.Many_Valued_Logic` (covered by `verify-result-heyting-algebra`).
  - `Bastet_Result.Unsafe.from_ok` / `from_error` exception behavior and `Show` formatting.
