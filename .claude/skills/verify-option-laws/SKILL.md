---
name: verify-option-laws
description: "Formally verify Bastet_Option (src/Bastet_Option.res) Ord/Eq, Monoid/Semigroup, Alt/Plus/Alternative, Monad/Applicative, and Traversable laws using Z3 QF_LIA and real-code replay. Use whenever editing src/Bastet_Option.res."
---

# Verify `Bastet_Option` Algebraic Laws

**Property:** For any lawful inner instances, `Bastet_Option` satisfies total order (`Ord`/`Eq`), monoid/semigroup (`Monoid`/`Semigroup`), `Alt`/`Plus`/`Alternative`, `Monad`/`Applicative`, and `Traversable` laws.

**Harm if broken:** Incorrect `None`/`Some` handling silently breaks ordering, monoid identity/associativity, or `Alternative` distributivity.

## Coverage and sync commit

- **Sync commit:** `505c817` (`docs(agents): add FP style, hierarchy, parity, and verification rules (#32)`)
- **Covered code:**
  - `src/Bastet_Option.res` — `Functor`, `Apply`, `Applicative`, `Monad`, `Magma`, `Semigroup`, `Monoid`, `Alt`, `Plus`, `Alternative`, `Foldable`, `Traversable`, `Eq`, `Ord`
  - `src/Bastet_Option.res.mjs` — compiled JS
- **Verification artifacts:**
  - `verification/option-laws/option_laws.smt2` — Z3 `QF_LIA` exhaustive checks over `option<Int>`
  - `verification/option-laws/verify.mjs` — single runner combining code-to-model sync checks, Z3 checks, and real-code replay

## Step 1: Check whether your change touches covered code

Run:

```bash
git diff 505c817 -- src/Bastet_Option.res
```

If that diff is empty and your working tree has no unstaged edits to `src/Bastet_Option.res`, this check does not need to be re-run. If it is non-empty, proceed to Step 2.

## Step 2: Run the verification

Requires Node.js (repo toolchain) and Z3 (`brew install z3` on macOS, `apt install z3` on Debian/Ubuntu; verified with Z3 5.4.1).

```bash
yarn build && node verification/option-laws/verify.mjs
```

Runtime is ~0.2 seconds for `verify.mjs` (plus `yarn build`).

## Step 3: Interpret the output (real bug vs modeling error vs known findings)

Every line is tagged `[PASS]`, `[FINDING]`, or `[FAIL]`:

- **`[FAIL]` on `Model sync (...)`**: You changed `Ord.compare`, `Semigroup`/`Monoid`, or `Alt.alt` in `src/Bastet_Option.res` without updating `option_laws.smt2` and `verify.mjs`. Update the SMT model and sync regexes to match the new compiled JS, then re-run.
- **`[FAIL]` on `Z3: ...` or `Real code: ...`**: A previously proven law broke. Trace the counterexample against `src/Bastet_Option.res.mjs`. This is a **real bug**.

## Step 4: Update the verification when changing `src/Bastet_Option.res`

1. Run `yarn build` and inspect the compiled JS in `src/Bastet_Option.res.mjs`.
2. Update `verification/option-laws/option_laws.smt2` and sync regexes in `verification/option-laws/verify.mjs` to match.
3. Re-run `yarn build && node verification/option-laws/verify.mjs` and `yarn test`.
4. Update the **Sync commit** hash at the top of this file, in `option_laws.smt2`, and in the `git diff` command in Step 1.

## Scope and assumptions

- **Verified exhaustively (Z3 `QF_LIA`):**
  - `Option.Ord` / `Option.Eq` total order laws (reflexivity, antisymmetry, transitivity, `eq` consistency).
  - `Option.Monoid` / `Option.Semigroup` associativity and identity over `(Int, +)`.
  - `Option.Alt` / `Option.Plus` associativity and identity.
- **Verified by real-code execution (`verify.mjs`):**
  - `Option.Monad`, `Option.Applicative`, `Option.Alternative`, `Option.Traversable`, and absence of unlawful `Option.Quasigroup` / `Option.Loop` exports.
- **Not covered:**
  - `Option.Quasigroup` and `Option.Loop` (intentionally removed: adjoining `None` as a fresh identity element destroys cancellativity whenever the inner quasigroup has an identity or neutral pair, matching other FP ecosystems such as Haskell, PureScript, Cats, and fp-ts).
  - Non-commutative inner semigroups in the SMT model (only `(Int, +)` is modeled in SMT; `Option.Magma` preserves argument order `M.append(a, b)`).
  - `Option.Show` string formatting.
