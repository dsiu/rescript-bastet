---
name: verify-functions-power-scan
description: "Formally verify Bastet_Functions (src/Bastet_Functions.res) Monoid.power via Z3 strong-induction and termination proofs over all 2^32 signed 32-bit exponents, plus real-code differential checks for Traversable.Scan (scan_left, scan_right) and Foldable (intercalate, surround_map). Use whenever editing src/Bastet_Functions.res."
---

# Verify `Bastet_Functions` (`Monoid.power`, `Traversable.Scan`, `Foldable`)

**Property:** For every signed 32-bit exponent `p` and any lawful `MONOID`, `Bastet_Functions.Monoid.power(x, p)` terminates in at most 31 recursive steps and equals `x^p` (or `M.empty` for `p <= 0`), and `Traversable.Scan.scan_left`/`scan_right` and `Foldable.Monoid.intercalate`/`Semigroup.surround_map` match their exact non-commutative prefix/suffix and delimiter specifications.

**Harm if broken:** A recursion base-case or parity bug in `Monoid.power` causes stack overflow on negative exponents or wrong powers on odd/even inputs, and a state-threading reversal in `State_Left`/`State_Right` silently corrupts prefix/suffix scans for every `Traversable` container in the library.

## Coverage and sync commit

- **Sync commit:** `505c817` (`docs(agents): add FP style, hierarchy, parity, and verification rules (#32)`)
- **Covered code:**
  - `src/Bastet_Functions.res` — `Monoid.power`, `Foldable.Semigroup.surround_map`, `Foldable.Monoid.intercalate` & `intercalate_map`, `Traversable.Internal` (`State_Left`, `State_Right`, `Map_Accum`) & `Traversable.Scan` (`scan_left`, `scan_right`)
  - `src/Bastet_Functions.res.mjs` — compiled JS for `Monoid.power` (lines 13–31), `Foldable` (lines 238–288), and `Traversable` (lines 345–470)
- **Verification artifacts:**
  - `verification/functions-power-scan/monoid_power.smt2` — Z3 `AUFLIA` proof of strict descent (`1 <= (p/2|0) < p`), base cases (`p <= 1`), and even/odd inductive steps over all `2^32` signed 32-bit exponents and any lawful `MONOID`
  - `verification/functions-power-scan/verify.mjs` — single runner combining code-to-model sync checks on `src/Bastet_Functions.res.mjs`, Z3 proofs, and real-code differential checks for `Monoid.power`, `Traversable.Scan`, `intercalate`, and `surround_map`

## Step 1: Check whether your change touches covered code

Run:

```bash
git diff 505c817 -- src/Bastet_Functions.res
```

If that diff is empty and your working tree has no unstaged edits to `src/Bastet_Functions.res`, this check does not need to be re-run. If it is non-empty, proceed to Step 2.

## Step 2: Run the verification

Requires Node.js (repo toolchain) and Z3 (`brew install z3` on macOS, `apt install z3` on Debian/Ubuntu; verified with Z3 5.4.1).

```bash
yarn build && node verification/functions-power-scan/verify.mjs
```

Runtime is ~0.06 seconds for `verify.mjs` (plus `yarn build`).

## Step 3: Interpret the output (real bug vs modeling error)

Every line is tagged `[PASS]` or `[FAIL]`:

- **`[FAIL]` on `Model sync (...)`**: You intentionally changed `Monoid.power`, `scan_left`, or `scan_right` in `src/Bastet_Functions.res` so `src/Bastet_Functions.res.mjs` no longer matches `monoid_power.smt2` or `verify.mjs`. Update the SMT model and sync regexes to match the new compiled JS, then re-run.
- **`[FAIL]` on `Z3: Monoid.power ...`**: Termination or an inductive correctness step broke. Inspect the printed Z3 counterexample and trace it against `src/Bastet_Functions.res.mjs`. This is a **real bug**.
- **`[FAIL]` on `Real code: ...`**: `Monoid.power`, `scan_left`/`scan_right`, `intercalate`, or `surround_map` diverged from its exact specification on real inputs. This is a **real bug** in your change.

At commit `505c817`, `verify.mjs` exits with status `0` (`12 passed, 0 finding(s), 0 failure(s)`).

## Step 4: Update the verification when changing `src/Bastet_Functions.res`

If your change intentionally modifies `Monoid.power`, `Traversable.Scan`, or `Foldable` in `src/Bastet_Functions.res`:

1. Run `yarn build` and inspect the compiled JS in `src/Bastet_Functions.res.mjs`.
2. Update `verification/functions-power-scan/monoid_power.smt2` if `Monoid.power`'s recurrence or guards changed.
3. Update the sync checks in `verification/functions-power-scan/verify.mjs` to match the new compiled JS.
4. Re-run `yarn build && node verification/functions-power-scan/verify.mjs` and `yarn test`.
5. Only after confirming the SMT model and real-code checks accurately describe the new code, update the **Sync commit** hash at the top of this file, in `monoid_power.smt2`, and in the `git diff` command in Step 1.

## Scope and assumptions

- **Verified exhaustively (Z3 `AUFLIA`):**
  - `Monoid.power` termination (`1 <= (p/2|0) < p` for `2 <= p <= 2^31 - 1`), base cases (`p <= 1`), and even/odd strong-induction steps over all `2^32` signed 32-bit exponents and any lawful `MONOID`.
- **Verified by real-code execution (`verify.mjs`):**
  - `Monoid.power` against linear repetition and the exponent-addition law on `String.Monoid` and `Int.Additive.Monoid` for `p in [-2^31, 1000]`.
  - `Traversable.Scan.scan_left` and `scan_right` against non-commutative prefix/suffix specs on `Bastet_Array.Traversable` and `Bastet_List.Traversable` for `n = 0..8`.
  - `Foldable.Monoid.intercalate`, `intercalate_map`, and `Foldable.Semigroup.surround_map` for `n = 0..6`.
- **Not covered:**
  - Unlawful `MONOID` instances (e.g., `Int.Multiplicative` under 32-bit overflow) or out-of-memory errors when `String.Monoid` power exceeds V8 max string length.
  - Other helpers in `Bastet_Functions.res` (`Apply.lift2..lift5`, `Monad.compose_kliesli`, `Foldable.Monad.fold_monad`).
