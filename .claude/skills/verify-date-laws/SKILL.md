---
name: verify-date-laws
description: "Formally verify Bastet_Date (src/Bastet_Date.res) Ord/Eq, Monoid, Semigroup, and Medial_Magma laws under exact ECMA-262 Date semantics (+-8.64e15 ms and Invalid Date / NaN) using Z3 QF_LIA and real-code replay. Use whenever editing src/Bastet_Date.res."
---

# Verify `Bastet_Date` (`Ord`, `Eq`, `Monoid`, `Semigroup`, `Medial_Magma`)

**Property:** Under exact ECMA-262 `Date` semantics (integer milliseconds in `[-8.64e15, +8.64e15]` plus `Invalid Date` / `NaN`), `Bastet_Date.Ord` and `Bastet_Date.Eq` form a total order, `Bastet_Date.Monoid` satisfies left/right identity, and `Bastet_Date.Semigroup` / `Medial_Magma` satisfy associativity and bicommutativity.

**Harm if broken:** Incorrect `NaN` ordering violates transitivity/antisymmetry in sorting or maps, and intermediate timestamp overflow silently turns valid `Date` computations into `Invalid Date` (`NaN`), breaking `Semigroup` associativity and `Medial_Magma` bicommutativity.

## Coverage and sync commit

- **Sync commit:** `93e5600` (`perf(array): compare Array.Ord elements directly (#11)`)
- **Covered code:**
  - `src/Bastet_Date.res` — `Magma`, `Medial_Magma`, `Semigroup`, `Monoid`, `Ord`, `Eq` (lines 3–41)
  - `src/Bastet_Date.res.mjs` — compiled JS
- **Verification artifacts:**
  - `verification/date-laws/date_laws.smt2` — Z3 `QF_LIA` exact ECMA-262 Date model
  - `verification/date-laws/verify.mjs` — single runner combining code-to-model sync checks, Z3 checks, and real-code replay

## Step 1: Check whether your change touches covered code

Run:

```bash
git diff 93e5600 -- src/Bastet_Date.res
```

If that diff is empty and your working tree has no unstaged edits to `src/Bastet_Date.res`, this check does not need to be re-run. If it is non-empty, proceed to Step 2.

## Step 2: Run the verification

Requires Node.js (repo toolchain) and Z3 (`brew install z3` on macOS, `apt install z3` on Debian/Ubuntu; verified with Z3 5.4.1).

```bash
yarn build && node verification/date-laws/verify.mjs
```

Runtime is ~0.06 seconds for `verify.mjs` (plus `yarn build`).

## Step 3: Interpret the output (real bug vs modeling error vs known findings)

Every line is tagged `[PASS]`, `[FINDING]`, or `[FAIL]`:

- **`[FAIL]` on `Model sync (...)`**: You changed `append`, `Ord.compare`, or `Monoid.empty` in `src/Bastet_Date.res` without updating `date_laws.smt2` and `verify.mjs`. Update the SMT model and sync regexes to match the new compiled JS, then re-run.
- **`[FAIL]` on `Z3: Date.Ord ...`, `Z3: Date.Monoid ...`, or `Real code: ...`**: A previously proven law broke. Trace the counterexample against `src/Bastet_Date.res.mjs`. This is a **real bug**.
- **`[FINDING]` on `Date.Semigroup.associativity` and `Date.Medial_Magma.bicommutativity`**: Two **known real bugs** at commit `93e5600`. Because ECMA-262 `new Date(ms)` returns `Invalid Date` (`NaN`) whenever `|ms| > 8.64e15`, adding valid dates whose intermediate sum exceeds `±8.64e15` ms produces `Invalid Date` on one association and a valid `Date` on the other (e.g., `dPos = new Date(5e15)`, `dNeg = new Date(-5e15)`: `(dPos <:> dPos) <:> dNeg` is `Invalid Date` while `dPos <:> (dPos <:> dNeg)` is `new Date(5e15)`).

  Because of these two findings, `verify.mjs` exits with status `1` on commit `93e5600` with `7 passed, 2 finding(s), 0 failure(s)`.

## Step 4: Update the verification when changing `src/Bastet_Date.res`

1. Run `yarn build` and inspect the compiled JS in `src/Bastet_Date.res.mjs`.
2. Update `verification/date-laws/date_laws.smt2` and sync regexes in `verification/date-laws/verify.mjs` to match.
3. Re-run `yarn build && node verification/date-laws/verify.mjs` and `yarn test`.
4. Update the **Sync commit** hash at the top of this file, in `date_laws.smt2`, and in the `git diff` command in Step 1.

## Scope and assumptions

- **Verified exhaustively (Z3 `QF_LIA`):**
  - `Date.Ord` and `Date.Eq` total order laws over all ECMA-262 valid dates `[-8.64e15, +8.64e15]` ms and `Invalid Date` (`NaN`).
  - `Date.Monoid` left/right identity for all valid dates and `Invalid Date`.
  - `Date.Semigroup` associativity and `Date.Medial_Magma` bicommutativity (exposes Findings 1 and 2).
- **Verified by real-code execution (`verify.mjs`):**
  - Boundary dates (`±8.64e15`, `-0.0`, `+0.0`, `NaN`) for `Ord` and `Monoid`, plus direct reproduction of both overflow findings.
- **Not covered:**
  - Sub-millisecond float inputs passed directly to `Date.fromTime` (ECMA-262 truncates timestamps toward zero to integer milliseconds upon construction).
