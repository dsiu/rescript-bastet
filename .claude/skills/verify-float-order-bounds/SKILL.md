---
name: verify-float-order-bounds
description: "Formally verify Bastet_Float (src/Bastet_Float.res) Eq, Ord, Bounded, and approximately_equal exhaustively over all 2^64 IEEE-754 Float64 bit patterns using Z3 QF_FP and real-code replay. Use whenever editing src/Bastet_Float.res or changing float equality, ordering, bounds, or approximately_equal."
---

# Verify `Bastet_Float` (`Eq`, `Ord`, `Bounded`, `approximately_equal`)

**Property:** Across all `2^64` IEEE-754 Float64 bit patterns, `Bastet_Float.Ord` and `Eq` form a total order consistent with equality, `Bastet_Float.Bounded` brackets every finite float (`bottom <= a <= top`), and `Bastet_Float.approximately_equal(~tolerance, a, a)` is reflexive for every `tolerance >= 0.0`.

**Harm if broken:** Because `__tests__/Test_Float.res` only generates strictly positive finite floats (`> 0.0`), bugs on `0.0`, negative floats, `+/-Infinity`, and `NaN` silently break `Bounded` clamping, sorting, and approximate equality checks while the test suite stays green.

## Coverage and sync commit

- **Sync commit:** `93e5600` (`perf(array): compare Array.Ord elements directly (#11)`)
- **Covered code:**
  - `src/Bastet_Float.res` — `approximately_equal` (lines 8–9), `Eq` (lines 125–129), `Ord` (lines 131–135), `Bounded` (lines 137–143)
  - `src/Bastet_Float.res.mjs` — compiled JS for `approximately_equal` (lines 10–12), `Eq`/`Ord`/`Bounded` (lines 155–175)
- **Verification artifacts:**
  - `verification/float-order-bounds/float_laws.smt2` — Z3 `QF_FP` IEEE-754 Float64 specification over all `2^64` bit patterns
  - `verification/float-order-bounds/verify.mjs` — single runner combining code-to-model sync checks on `src/Bastet_Float.res.mjs`, Z3 exhaustive proofs, and real-code replay against `src/Bastet_Float.res.mjs` and `src/Bastet_Verify.res.mjs`

## Step 1: Check whether your change touches covered code

Run:

```bash
git diff 93e5600 -- src/Bastet_Float.res
```

If that diff is empty and your working tree has no unstaged edits to `src/Bastet_Float.res`, this check does not need to be re-run. If it is non-empty, proceed to Step 2.

## Step 2: Run the verification

Requires Node.js (repo toolchain) and Z3 (`brew install z3` on macOS, `apt install z3` on Debian/Ubuntu; verified with Z3 5.4.1).

```bash
yarn build && node verification/float-order-bounds/verify.mjs
```

Runtime is ~0.3 seconds for `verify.mjs` (plus `yarn build`).

## Step 3: Interpret the output (real bug vs modeling error vs known findings)

Every line is tagged `[PASS]`, `[FINDING]`, or `[FAIL]`:

- **`[FAIL]` on `Model sync (...)`**: You intentionally changed `approximately_equal`, `Ord`, or `Bounded` in `src/Bastet_Float.res` so `src/Bastet_Float.res.mjs` no longer matches `float_laws.smt2`. This is a **modeling drift** error — update `float_laws.smt2` and the sync regexes in `verify.mjs` to match the new compiled JS, then re-run.
- **`[FAIL]` on `Real code: ...`**: The compiled `src/Bastet_Float.res.mjs` failed a law on boundary floats or diverged from a Z3 finding. This is a **real bug** in your change.
- **`[FAIL]` on `Z3: Ord + Eq ... non-NaN`, `Z3: Bounded ... positive`, or `Z3: approximately_equal ... finite`**: A previously proven property broke. Read the printed counterexample and trace it against `src/Bastet_Float.res.mjs`. This is a **real bug**.
- **`[FINDING]` on `Z3: Ord ... NaN`, `Z3: Bounded.bottom ...`, and `Z3: approximately_equal ... +/-Infinity`**: Three **known real findings** at commit `93e5600`:
  1. **`Bounded.bottom` is `Number.MIN_VALUE` (`+5e-324`), not `-Number.MAX_VALUE`:** `Bounded.bottom <= a` fails for `0.0` and every negative finite float (e.g., `Bastet_Verify.Compare.Bounded(Bastet_Float.Bounded).bounded(0.0)` and `bounded(-1.0)` are both `false`).
  2. **`Ord.compare` breaks reflexivity and antisymmetry on `NaN`:** `unsafe_compare(NaN, NaN)` returns `"greater_than"`, and both `unsafe_compare(NaN, x)` and `unsafe_compare(x, NaN)` return `"greater_than"`.
  3. **`approximately_equal(~tolerance, a, a)` returns `false` on `+/-Infinity`:** `Infinity -. Infinity` evaluates to `NaN`, so `Math.abs(NaN) <= tolerance` is `false` for every `tolerance >= 0.0`.

  Because of these three findings, `verify.mjs` exits with status `1` on commit `93e5600` with `8 passed, 3 finding(s), 0 failure(s)`.

## Step 4: Update the verification when changing `src/Bastet_Float.res`

If your change intentionally modifies `approximately_equal`, `Eq`, `Ord`, or `Bounded` in `src/Bastet_Float.res`:

1. Run `yarn build` and inspect the compiled JS in `src/Bastet_Float.res.mjs`.
2. Update `verification/float-order-bounds/float_laws.smt2` so every SMT definition (`cmp_lt`/`cmp_eq`/`cmp_gt`, `FP_MIN_VALUE`/`FP_MAX_VALUE`, `approximately_equal`) matches the exact compiled JS.
3. Update the sync checks in `verification/float-order-bounds/verify.mjs` to match the new compiled JS.
4. Re-run `yarn build && node verification/float-order-bounds/verify.mjs` and `yarn test`.
5. Only after confirming the SMT model and real-code checks accurately describe the new code, update the **Sync commit** hash at the top of this file, in `float_laws.smt2`, and in the `git diff` command in Step 1.

## Scope and assumptions

- **Verified exhaustively (Z3 `QF_FP` over all `2^64` IEEE-754 Float64 bit patterns):**
  - `Ord` reflexivity, antisymmetry, transitivity, and `Eq`–`Ord` consistency over all non-NaN floats (including `-0.0`, `+0.0`, subnormals, `+/-Infinity`) — proven; over all floats including `NaN` — exposes Finding 2.
  - `Bounded.bottom <= a <= Bounded.top` over all strictly positive finite floats — proven; over all finite floats — exposes Finding 1.
  - `approximately_equal(~tolerance, a, a)` for all finite floats and `tolerance >= 0.0` — proven; for all non-NaN floats including `+/-Infinity` — exposes Finding 3.
- **Verified by real-code execution (`verify.mjs`):**
  - Replays non-NaN boundary floats (`-Infinity`, `-MAX_VALUE`, `-1.0`, `-MIN_VALUE`, `-0.0`, `+0.0`, `+MIN_VALUE`, `1.0`, `+MAX_VALUE`, `+Infinity`) and all 3 Z3 findings directly against `src/Bastet_Float.res.mjs` and `src/Bastet_Verify.res.mjs`.
- **Not covered:**
  - Floating-point rounding and overflow in `Semiring`, `Ring`, `Division_Ring`, `Euclidean_Ring`, and `Field` (already documented in `src/Bastet_Float.res` lines 3–6).
  - Transitivity of `approximately_equal` (approximate equality is inherently non-transitive).
