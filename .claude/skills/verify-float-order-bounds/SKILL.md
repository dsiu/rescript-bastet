---
name: verify-float-order-bounds
description: "Formally verify Bastet_Float (src/Bastet_Float.res) Eq, Ord, Bounded, and approximately_equal exhaustively over all 2^64 IEEE-754 Float64 bit patterns using Z3 QF_FP and real-code replay. Use whenever editing src/Bastet_Float.res or changing float equality, ordering, bounds, or approximately_equal."
---

# Verify `Bastet_Float` (`Eq`, `Ord`, `Bounded`, `approximately_equal`)

**Property:** Across all `2^64` IEEE-754 Float64 bit patterns, `Bastet_Float.Ord` and `Eq` form a total order consistent with equality (delegating to ReScript `Float.compare` with `NaN` ordered least and equal to itself), `Bastet_Float.Bounded` brackets every finite float (`bottom <= a <= top` with `bottom = -Number.MAX_VALUE`, `top = Number.MAX_VALUE`), and `Bastet_Float.approximately_equal(~tolerance, a, a)` is reflexive for every non-`NaN` float (including `+/-Infinity`) and `tolerance >= 0.0`, while rejecting `NaN` operands and negative/`NaN` tolerances.

**Harm if broken:** Because property tests over finite positive floats do not exercise `0.0`, negative floats, `+/-Infinity`, and `NaN`, bugs on these values silently break `Bounded` clamping, sorting, and approximate equality checks while the test suite stays green.

## Coverage and sync commit

- **Sync commit:** `505c817` (`docs(agents): add FP style, hierarchy, parity, and verification rules (#32)`)
- **Covered code:**
  - `src/Bastet_Float.res` — `approximately_equal` (lines 8–9), `Eq` (lines 125–129), `Ord` (lines 131–140), `Bounded` (lines 142–148)
  - `src/Bastet_Float.res.mjs` — compiled JS for `approximately_equal` (lines 6–16), `Eq`/`Ord`/`Bounded` (lines 162–200)
- **Verification artifacts:**
  - `verification/float-order-bounds/float_laws.smt2` — Z3 `QF_FP` IEEE-754 Float64 specification over all `2^64` bit patterns
  - `verification/float-order-bounds/verify.mjs` — single runner combining code-to-model sync checks on `src/Bastet_Float.res.mjs`, Z3 exhaustive proofs, and real-code replay against `src/Bastet_Float.res.mjs` and `src/Bastet_Verify.res.mjs`

## Step 1: Check whether your change touches covered code

Run:

```bash
git diff 505c817 -- src/Bastet_Float.res
```

If that diff is empty and your working tree has no unstaged edits to `src/Bastet_Float.res`, this check does not need to be re-run. If it is non-empty, proceed to Step 2.

## Step 2: Run the verification

Requires Node.js (repo toolchain) and Z3 (`brew install z3` on macOS, `apt install z3` on Debian/Ubuntu; verified with Z3 5.4.1).

```bash
yarn build && node verification/float-order-bounds/verify.mjs
```

Runtime is ~0.3 seconds for `verify.mjs` (plus `yarn build`).

## Step 3: Interpret the output (real bug vs modeling error)

Every line is tagged `[PASS]`, `[FINDING]`, or `[FAIL]`:

- **`[FAIL]` on `Model sync (...)`**: You intentionally changed `approximately_equal`, `Eq`, `Ord`, or `Bounded` in `src/Bastet_Float.res` so `src/Bastet_Float.res.mjs` no longer matches `float_laws.smt2`. This is a **modeling drift** error — update `float_laws.smt2` and the sync regexes in `verify.mjs` to match the new compiled JS, then re-run.
- **`[FAIL]` on `Real code: ...`**: The compiled `src/Bastet_Float.res.mjs` failed a law on boundary floats. This is a **real bug** in your change.
- **`[FAIL]` on `Z3: ...`**: A previously proven property broke. Read the counterexample and trace it against `src/Bastet_Float.res.mjs`. This is a **real bug**.

## Step 4: Update the verification when changing `src/Bastet_Float.res`

If your change intentionally modifies `approximately_equal`, `Eq`, `Ord`, or `Bounded` in `src/Bastet_Float.res`:

1. Run `yarn build` and inspect the compiled JS in `src/Bastet_Float.res.mjs`.
2. Update `verification/float-order-bounds/float_laws.smt2` so every SMT definition (`float_eq`, `cmp_lt`/`cmp_eq`/`cmp_gt`, `FP_NEG_MAX_VALUE`/`FP_MAX_VALUE`, `approx_eq`) matches the exact compiled JS.
3. Update the sync checks in `verification/float-order-bounds/verify.mjs` to match the new compiled JS.
4. Re-run `yarn build && node verification/float-order-bounds/verify.mjs` and `yarn test`.
5. Only after confirming the SMT model and real-code checks accurately describe the new code, update the **Sync commit** hash at the top of this file, in `float_laws.smt2`, and in the `git diff` command in Step 1.

## Scope and assumptions

- **Verified exhaustively (Z3 `QF_FP` over all `2^64` IEEE-754 Float64 bit patterns):**
  - `Ord` trichotomy, reflexivity, antisymmetry, transitivity, `NaN`-least ordering (matching ReScript `Float.compare`), `Eq` equivalence laws, and `Eq`–`Ord` consistency over all `2^64` Float64 bit patterns (including `-0.0`, `+0.0`, subnormals, `+/-Infinity`, and all `NaN` payloads).
  - `Bounded.bottom <= a <= Bounded.top` (`-Number.MAX_VALUE <= a <= Number.MAX_VALUE`) over all finite Float64 values.
  - `approximately_equal(~tolerance, a, a)` for all non-`NaN` Float64 values (including `+/-Infinity`) and `tolerance >= 0.0`, plus rejection of `NaN` operands and negative/`NaN` tolerances over all `2^64` Float64 bit patterns.
- **Verified by real-code execution (`verify.mjs`):**
  - Replays all boundary floats (`-Infinity`, `-MAX_VALUE`, `-1.0`, `-MIN_VALUE`, `-0.0`, `+0.0`, `+MIN_VALUE`, `1.0`, `+MAX_VALUE`, `+Infinity`, `NaN`) directly against `src/Bastet_Float.res.mjs` and `src/Bastet_Verify.res.mjs`.
- **Not covered:**
  - Floating-point rounding and overflow in `Semiring`, `Ring`, `Division_Ring`, `Euclidean_Ring`, and `Field` (already documented in `src/Bastet_Float.res` lines 3–6).
  - Non-finite values (`-Infinity`, `+Infinity`, `NaN`) are outside `Bounded`'s finite `[-Number.MAX_VALUE, +Number.MAX_VALUE]` range.
  - Transitivity of `approximately_equal` (approximate equality is inherently non-transitive).
