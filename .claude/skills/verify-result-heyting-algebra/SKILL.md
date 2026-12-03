---
name: verify-result-heyting-algebra
description: "Formally verify Bastet_Result.Many_Valued_Logic (src/Bastet_Result.res) Bounded_Distributive_Lattice, Heyting_Algebra, and Boolean_Algebra laws using Z3 QF_LIA and real-code replay on H4 = Heyting_Algebra(Bool, Bool) and nested H8 = Heyting_Algebra(H4, H4). Use whenever editing Many_Valued_Logic in src/Bastet_Result.res."
---

# Verify `Bastet_Result.Many_Valued_Logic` (`Lattice`, `Heyting_Algebra`, `Boolean_Algebra`)

**Property:** For any lawful `Ok` and `Error` sub-algebras, `Bastet_Result.Many_Valued_Logic.Bounded_Distributive_Lattice` satisfies all distributive lattice laws under strict equality, and `Heyting_Algebra` / `Boolean_Algebra` satisfy `pseudocomplement`, `relative_pseudocomplement`, and `excluded_middle` under `Quasireflexive_Eq` / `Quasireflexive_Ord`.

**Harm if broken:** A broken negation or implication branch silently violates Heyting residuation (`(c && a) <= b <=> c <= (a => b)`) or excluded middle, especially when `Many_Valued_Logic.Heyting_Algebra` is composed over a sub-algebra with more than two elements (such as nesting `Heyting_Algebra` over itself), which the existing `Bool`-only tests never exercise.

## Coverage and sync commit

- **Sync commit:** `93e5600` (`perf(array): compare Array.Ord elements directly (#11)`)
- **Covered code:**
  - `src/Bastet_Result.res` — `Many_Valued_Logic` (`Quasireflexive_Eq`, `Quasireflexive_Ord`, `Join_Semilattice`, `Meet_Semilattice`, `Bounded_Distributive_Lattice`, `Heyting_Algebra`, `Boolean_Algebra`, lines 174–322)
  - `src/Bastet_Result.res.mjs` — compiled JS for `Heyting_Algebra` (lines 902–1030)
- **Verification artifacts:**
  - `verification/result-heyting-algebra/heyting_laws.smt2` — Z3 `QF_LIA` exhaustive checks over 2-element (`Bool`) and 3-element (intermediate-value) sub-algebras
  - `verification/result-heyting-algebra/verify.mjs` — single runner combining code-to-model sync checks on `src/Bastet_Result.res.mjs`, Z3 checks, and real-code replay on `H4 = Heyting_Algebra(Bool, Bool)` and `H8 = Heyting_Algebra(H4, H4)`

## Step 1: Check whether your change touches covered code

Run:

```bash
git diff 93e5600 -- src/Bastet_Result.res
```

If that diff is empty and your working tree has no unstaged edits to `src/Bastet_Result.res`, this check does not need to be re-run. If it is non-empty, proceed to Step 2.

## Step 2: Run the verification

Requires Node.js (repo toolchain) and Z3 (`brew install z3` on macOS, `apt install z3` on Debian/Ubuntu; verified with Z3 5.4.1).

```bash
yarn build && node verification/result-heyting-algebra/verify.mjs
```

Runtime is ~0.2 seconds for `verify.mjs` (plus `yarn build`).

## Step 3: Interpret the output (real bug vs modeling error vs known findings)

Every line is tagged `[PASS]`, `[FINDING]`, or `[FAIL]`:

- **`[FAIL]` on `Model sync (...)`**: You intentionally changed `not` or `implies` in `Bastet_Result.Many_Valued_Logic.Heyting_Algebra` without updating `heyting_laws.smt2` and `verify.mjs`. Update the SMT model and sync regexes to match the new compiled JS, then re-run.
- **`[FAIL]` on `Z3: Bounded_Distributive_Lattice ...`, `Z3: Heyting_Algebra & Boolean_Algebra ... 2-element`, or `Real code: H4 ...`**: A previously proven law broke. Trace the counterexample against `src/Bastet_Result.res.mjs`. This is a **real bug**.
- **`[FINDING]` on `3-element` sub-algebras**: Two **known real bugs** at commit `93e5600` caused by the catch-all fallback `| a' => a'` in `Heyting_Algebra.not` (`src/Bastet_Result.res:306`), which leaves any intermediate value (neither `top` nor `bottom` of `Ok`/`Error`) with the same `Ok`/`Error` tag instead of flipping it:
  1. **`relative_pseudocomplement` fails on nested `H8 = Heyting_Algebra(H4, H4)`:** For `a = Ok(Error(true))`, `b = Error(Error(false))` (`bottom`), `c = Ok(Ok(true))` (`top`), `not(a)` stays `Ok(Error(true))`, so `implies(a, b)` is `Ok(...)` and `c <= implies(a, b)` is `true` while `meet(c, a) <= b` is `false`.
  2. **`excluded_middle` fails on nested `H8 = Heyting_Algebra(H4, H4)`:** For `a = Error(Error(true))`, `not(a)` stays `Error(Error(true))`, so `join(a, not(a))` is `Error(...)`, which does not equal `top = Ok(...)` even under `Quasireflexive_Eq`.

  Because of these two findings, `verify.mjs` exits with status `1` on commit `93e5600` with `6 passed, 2 finding(s), 0 failure(s)`.

## Step 4: Update the verification when changing `src/Bastet_Result.res`

If your change intentionally modifies `Many_Valued_Logic` in `src/Bastet_Result.res`:

1. Run `yarn build` and inspect the compiled JS in `src/Bastet_Result.res.mjs`.
2. Update `verification/result-heyting-algebra/heyting_laws.smt2` (`not_tag`, `not_val`, `imp_tag`, `join_*`, `meet_*`) to match the new compiled JS.
3. Update the sync checks in `verification/result-heyting-algebra/verify.mjs` to match the new compiled JS.
4. Re-run `yarn build && node verification/result-heyting-algebra/verify.mjs` and `yarn test`.
5. Only after confirming the SMT model and real-code checks accurately describe the new code, update the **Sync commit** hash at the top of this file, in `heyting_laws.smt2`, and in the `git diff` command in Step 1.

## Scope and assumptions

- **Verified exhaustively (Z3 `QF_LIA`):**
  - `Bounded_Distributive_Lattice` laws under strict equality over 3-element chain sub-algebras (proven).
  - `Heyting_Algebra` and `Boolean_Algebra` laws over 2-element (`Bool`) sub-algebras under `Quasireflexive_Eq` / `Quasireflexive_Ord` (proven).
  - `Heyting_Algebra.relative_pseudocomplement` and `Boolean_Algebra.excluded_middle` over 3-element sub-algebras (exposes Findings 1 and 2).
- **Verified by real-code execution (`verify.mjs`):**
  - Exhaustive check of all 64 triples of `H4 = Heyting_Algebra(Bool, Bool)` and direct reproduction of both findings on nested `H8 = Heyting_Algebra(H4, H4)`.
- **Not covered:**
  - Non-linear (diamond / non-chain) sub-lattices and strict-equality Heyting laws (note `Many_Valued_Logic` intentionally uses `Quasireflexive_Eq`).
  - Other `Bastet_Result` functors (`Monad`, `Extend`, `Traversable`, `Bitraversable`).
