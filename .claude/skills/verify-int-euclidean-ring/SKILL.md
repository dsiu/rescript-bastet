---
name: verify-int-euclidean-ring
description: "Formally verify Bastet_Int (src/Bastet_Int.res) algebraic laws — Euclidean_Ring (degree, divide, modulo), Additive.Abelian_Group, Ord, and Bounded — exhaustively over all 2^32 signed 32-bit integers and all 2^64 pairs using Z3 QF_NIA and real-code replay. Use whenever editing src/Bastet_Int.res or changing int degree, division, modulo, negation, addition, ordering, or bounds."
---

# Verify `Bastet_Int` (`Euclidean_Ring`, `Additive.Abelian_Group`, `Ord`, `Bounded`)

**Property:** Across every signed 32-bit ReScript integer (`-2147483648 <= a <= 2147483647`) and every pair `(a, b)` with `b != 0`, `Bastet_Int.Ord` and `Bounded` form a bounded total order, `Bastet_Int.Additive.Abelian_Group` satisfies the abelian group laws under 32-bit wrapping arithmetic, and `Bastet_Int.Euclidean_Ring` satisfies the division identity `a == (a / b) * b + (a mod b)`, non-negative degree `0 <= degree(a) <= max_int` (with `degree(min_int) == max_int`), and strictly decreasing remainder degree `r == 0 || degree(r) < degree(b)` for all `b != 0` except the documented 32-bit `b == min_int` saturation ceiling (`README.md`: pairs `(±max_int, min_int)` where `degree(±max_int) == degree(min_int) == max_int`).

**Harm if broken:** Because `__tests__/Test_Int.res` restricts QuickCheck inputs to `[-215, 215]`, 32-bit boundary bugs (such as `min_int` wraparound in `degree`, `inverse`, or `divide`) silently violate Euclidean ring termination guarantees (e.g., GCD loops or degree-based reductions) and algebraic laws in user code while the entire test suite stays green.

## Coverage and sync commit

- **Sync commit:** `505c817` (`docs(agents): add FP style, hierarchy, parity, and verification rules (#32)`)
- **Covered code:**
  - `src/Bastet_Int.res` — `Additive` (`Magma` through `Abelian_Group`, lines 7–49), `Eq`/`Ord`/`Bounded` (lines 103–121), `Euclidean_Ring` (`degree`, `divide`, `modulo`, lines 151–164)
  - `src/Bastet_Int.res.mjs` — compiled JS for `append` (lines 9–11), `inverse` (lines 39–41), `Bounded` (lines 141–146), and `Euclidean_Ring` (`degree`, `divide`, `modulo`, lines 191–214)
- **Verification artifacts:**
  - `verification/int-euclidean-ring/int_laws.smt2` — Z3 `QF_NIA` specification over all `2^32` signed 32-bit ints and all `2^64` pairs `(a, b)`
  - `verification/int-euclidean-ring/verify.mjs` — single runner combining code-to-model sync checks on `src/Bastet_Int.res.mjs`, Z3 exhaustive proofs, and real-code replay against `src/Bastet_Int.res.mjs` and `src/Bastet_Verify.res.mjs`

## Step 1: Check whether your change touches covered code

Run:

```bash
git diff 505c817 -- src/Bastet_Int.res
```

If that diff is empty and your working tree has no unstaged edits to `src/Bastet_Int.res`, this check does not need to be re-run. If it is non-empty, proceed to Step 2.

## Step 2: Run the verification

Requires Node.js (repo toolchain) and Z3 (`brew install z3` on macOS, `apt install z3` on Debian/Ubuntu; verified with Z3 5.4.1).

```bash
yarn build && node verification/int-euclidean-ring/verify.mjs
```

Runtime is ~0.1 seconds for `verify.mjs` (plus `yarn build`).

## Step 3: Interpret the output (real bug vs modeling error vs known findings)

Every line is tagged `[PASS]`, `[FINDING]`, or `[FAIL]`:

- **`[FAIL]` on `Model sync (...)`**: You intentionally changed the implementation of `append`, `inverse`, `degree`, `divide`, `modulo`, or `Bounded` in `src/Bastet_Int.res` so the compiled JS in `src/Bastet_Int.res.mjs` no longer matches `int_laws.smt2`. This is a **modeling drift** error — update `int_laws.smt2` and the sync regexes in `verify.mjs` to match the new compiled JS, then re-run.
- **`[FAIL]` on `Real code: ...`**: The real compiled `src/Bastet_Int.res.mjs` failed a law check at 32-bit boundary values or diverged from the documented contract. This is a **real bug** in your change (or a model mismatch if you updated `int_laws.smt2` incorrectly).
- **`[FAIL]` on `Z3: ...`**: A previously proven property broke. Read the printed Z3 output and trace it against `src/Bastet_Int.res.mjs`. This is a **real bug**.

## Step 4: Update the verification when changing `src/Bastet_Int.res`

If your change intentionally modifies `src/Bastet_Int.res`:

1. Run `yarn build` and inspect the compiled JS in `src/Bastet_Int.res.mjs`.
2. Update `verification/int-euclidean-ring/int_laws.smt2` so every SMT definition (`add32`, `inv32`, `degree`, `is_trunc_div`) matches the exact compiled JS operators (including every `| 0` wrap).
3. Update the sync checks in `verification/int-euclidean-ring/verify.mjs` to match the new compiled JS.
4. Re-run `yarn build && node verification/int-euclidean-ring/verify.mjs` and `yarn test`.
5. Only after confirming the SMT model and real-code checks accurately describe the new code, update the **Sync commit** hash at the top of this file, in `int_laws.smt2`, and in the `git diff` command in Step 1.

## Scope and assumptions

- **Verified exhaustively (Z3 `QF_NIA`):**
  - `Ord` and `Bounded` laws over all `2^32` signed 32-bit integers (proven).
  - `Additive.Abelian_Group` laws over all `2^32` signed 32-bit integers, including `min_int` (proven).
  - `Euclidean_Ring` division identity `a == ((a / b) * b) + (a mod b)` and exact Float64 product bound `|q * b| <= 2^31 < 2^53` over all `2^64` pairs `(a, b)` with `b != 0` (proven).
  - `Euclidean_Ring.non_negative_degree` (`0 <= degree(a) <= max_int`) over all `2^32` signed 32-bit integers, including `min_int` (proven).
  - `Euclidean_Ring.remainder` degree bound over all `2^64` pairs with `b != 0` and `b != -2147483648` (proven), and over all `2^64` pairs with `b != 0` excluding only the two unavoidable 32-bit saturation pairs `(2147483647, -2147483648)` and `(-2147483647, -2147483648)` (proven).
- **Verified by real-code execution (`verify.mjs`):**
  - Replays boundary values (`min_int`, `min_int + 1`, `min_int + 2`, `-2..2`, `max_int - 1`, `max_int`) directly against the compiled `src/Bastet_Int.res.mjs` and `src/Bastet_Verify.res.mjs`, confirming `degree(min_int) === max_int`, in-contract `remainder` behavior (including `b = min_int` with `|a| < max_int`), and the documented `(±max_int, min_int)` saturation ceiling.
- **Not covered:**
  - `Euclidean_Ring.remainder` strict inequality at the two 32-bit `b == min_int` saturation pairs `(2147483647, -2147483648)` and `(-2147483647, -2147483648)`, where a 32-bit `degree: int => int` cannot strictly separate `|min_int| = 2^31` from `max_int = 2^31 - 1` (documented in `README.md` and tested in `__tests__/Test_Int.res`).
  - `Semiring.multiply` / `Multiplicative` overflow and IEEE-754 Float64 rounding when `|a * b| > 2^53` (already documented in `src/Bastet_Int.res` lines 3–5).
  - `Euclidean_Ring.submultiplicative` and `integral_domain` under 32-bit multiplicative overflow (`a * b | 0 == 0` for non-zero `a, b` such as `65536 * 65536 | 0 == 0`).
  - Division by zero exception behavior (`b == 0` throws `Division_by_zero` in `Primitive_int.div` / `Primitive_int.mod_`).
