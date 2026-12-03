---
name: verify-option-laws
description: "Formally verify Bastet_Option (src/Bastet_Option.res) Ord/Eq, Monoid/Semigroup, Alt/Plus/Alternative, Monad/Applicative, Traversable, and Quasigroup/Loop laws using Z3 QF_LIA and real-code replay. Use whenever editing src/Bastet_Option.res."
---

# Verify `Bastet_Option` Algebraic Laws

**Property:** For any lawful inner instances, `Bastet_Option` satisfies total order (`Ord`/`Eq`), monoid/semigroup (`Monoid`/`Semigroup`), `Alt`/`Plus`/`Alternative`, `Monad`/`Applicative`, `Traversable`, and `Quasigroup`/`Loop` cancellativity laws.

**Harm if broken:** Incorrect `None`/`Some` handling silently breaks ordering, monoid identity/associativity, `Alternative` distributivity, or `Quasigroup`/`Loop` cancellativity (`a <:> b == a <:> c => b == c`).

## Coverage and sync commit

- **Sync commit:** `93e5600` (`perf(array): compare Array.Ord elements directly (#11)`)
- **Covered code:**
  - `src/Bastet_Option.res` — `Functor`, `Apply`, `Applicative`, `Monad`, `Magma`, `Semigroup`, `Monoid`, `Quasigroup`, `Loop`, `Alt`, `Plus`, `Alternative`, `Foldable`, `Traversable`, `Eq`, `Ord` (lines 38–190)
  - `src/Bastet_Option.res.mjs` — compiled JS
- **Verification artifacts:**
  - `verification/option-laws/option_laws.smt2` — Z3 `QF_LIA` exhaustive checks over `option<Int>`
  - `verification/option-laws/verify.mjs` — single runner combining code-to-model sync checks, Z3 checks, and real-code replay

## Step 1: Check whether your change touches covered code

Run:

```bash
git diff 93e5600 -- src/Bastet_Option.res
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

- **`[FAIL]` on `Model sync (...)`**: You changed `Ord.compare`, `Quasigroup`/`Loop`, or `Alt.alt` in `src/Bastet_Option.res` without updating `option_laws.smt2` and `verify.mjs`. Update the SMT model and sync regexes to match the new compiled JS, then re-run.
- **`[FAIL]` on `Z3: Option.Ord ...`, `Z3: Option.Monoid ...`, `Z3: Option.Alt ...`, or `Real code: ...`**: A previously proven law broke. Trace the counterexample against `src/Bastet_Option.res.mjs`. This is a **real bug**.
- **`[FINDING]` on `Option.Quasigroup / Option.Loop`**: **Known real bug** at commit `93e5600`. `Option.Quasigroup` and `Option.Loop` reuse `Option.Magma.append` (which adjoins `None` as a fresh identity element). Whenever the inner quasigroup `Q` already has an identity element `e` (or any right/left neutral pair `a * e = a`), `Some(a) <:> Some(e) == Some(a) == Some(a) <:> None`, violating cancellativity (`Some(e) != None`). Reproduces directly on `Option.Quasigroup(Int.Additive.Quasigroup)` and `Option.Quasigroup(Int.Subtractive.Quasigroup)` with `(Some(1), Some(0), None)`.

  Because of this finding, `verify.mjs` exits with status `1` on commit `93e5600` with `9 passed, 1 finding(s), 0 failure(s)`.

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
  - `Option.Quasigroup` / `Option.Loop` cancellativity (exposes Finding 1).
- **Verified by real-code execution (`verify.mjs`):**
  - `Option.Monad`, `Option.Applicative`, `Option.Alternative`, `Option.Traversable`, and direct reproduction of the `Option.Quasigroup` finding on `Int.Additive` and `Int.Subtractive`.
- **Not covered:**
  - Non-commutative inner semigroups in the SMT model (only `(Int, +)` is modeled in SMT; `Option.Magma` preserves argument order `M.append(a, b)`).
  - `Option.Show` string formatting.
