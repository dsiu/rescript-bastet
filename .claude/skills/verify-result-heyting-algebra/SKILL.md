---
name: verify-result-heyting-algebra
description: "Formally verify Bastet_Result.Many_Valued_Logic (src/Bastet_Result.res) Bounded_Distributive_Lattice, Heyting_Algebra, Involutive_Heyting_Algebra, and Boolean_Algebra laws using Z3 QF_LIA and real-code replay on H4 = Heyting_Algebra(Bool, Bool), nested H8 = Heyting_Algebra(H4, H4), 3-element chain H6, and 4-element diamond HDiamond. Use whenever editing Many_Valued_Logic in src/Bastet_Result.res."
---

# Verify `Bastet_Result.Many_Valued_Logic` (`Lattice`, `Heyting_Algebra`, `Boolean_Algebra`)

**Property:** For any lawful `Ok` and `Error` sub-algebras, `Bastet_Result.Many_Valued_Logic.Bounded_Distributive_Lattice` satisfies all distributive lattice laws under strict equality, `Heyting_Algebra.pseudocomplement` holds under strict equality, and `Heyting_Algebra` / `Involutive_Heyting_Algebra` / `Boolean_Algebra` satisfy `relative_pseudocomplement`, `involution`, and `excluded_middle` under `Quasireflexive_Eq` / `Quasireflexive_Ord`.

**Harm if broken:** A broken negation or implication branch silently violates Heyting residuation (`(c && a) <= b <=> c <= (a => b)`) or excluded middle, especially when `Many_Valued_Logic.Heyting_Algebra` is composed over a sub-algebra with more than two elements (such as nesting `Heyting_Algebra` over itself or using a 3-element chain / 4-element diamond sub-algebra).

## Coverage and sync commit

- **Sync commit:** `505c817` (`docs(agents): add FP style, hierarchy, parity, and verification rules (#32)`)
- **Covered code:**
  - `src/Bastet_Result.res` — `Many_Valued_Logic` (`Quasireflexive_Eq`, `Quasireflexive_Ord`, `Join_Semilattice`, `Meet_Semilattice`, `Bounded_Distributive_Lattice`, `Heyting_Algebra`, `Involutive_Heyting_Algebra`, `Boolean_Algebra`, lines 168–316)
  - `src/Bastet_Result.res.mjs` — compiled JS for `Heyting_Algebra` (lines 890–990)
- **Verification artifacts:**
  - `verification/result-heyting-algebra/heyting_laws.smt2` — Z3 `QF_LIA` exhaustive checks over arbitrary finite chain sub-algebras (`n_ok >= 0, n_err >= 0`) and nested `H8 = Heyting_Algebra(H4, H4)`
  - `verification/result-heyting-algebra/verify.mjs` — single runner combining code-to-model sync checks on `src/Bastet_Result.res.mjs`, Z3 checks, and exhaustive real-code replay on `H4`, nested `H8`, 3-element chain `H6`, and 4-element diamond `HDiamond`

## Step 1: Check whether your change touches covered code

Run:

```bash
git diff 505c817 -- src/Bastet_Result.res
```

If that diff is empty and your working tree has no unstaged edits to `src/Bastet_Result.res`, this check does not need to be re-run. If it is non-empty, proceed to Step 2.

## Step 2: Run the verification

Requires Node.js (repo toolchain) and Z3 (`brew install z3` on macOS, `apt install z3` on Debian/Ubuntu; verified with Z3 5.4.1).

```bash
yarn build && node verification/result-heyting-algebra/verify.mjs
```

Runtime is ~0.2 seconds for `verify.mjs` (plus `yarn build`).

## Step 3: Interpret the output (real bug vs modeling error)

Every line is tagged `[PASS]`, `[FINDING]`, or `[FAIL]`:

- **`[FAIL]` on `Model sync (...)`**: You intentionally changed `not` or `implies` in `Bastet_Result.Many_Valued_Logic.Heyting_Algebra` without updating `heyting_laws.smt2` and `verify.mjs`. Update the SMT model and sync regexes to match the new compiled JS, then re-run.
- **`[FAIL]` on `Z3: ...` or `Real code: ...`**: A previously proven law broke. Trace the counterexample against `src/Bastet_Result.res.mjs`. This is a **real bug**.

## Step 4: Update the verification when changing `src/Bastet_Result.res`

If your change intentionally modifies `Many_Valued_Logic` in `src/Bastet_Result.res`:

1. Run `yarn build` and inspect the compiled JS in `src/Bastet_Result.res.mjs`.
2. Update `verification/result-heyting-algebra/heyting_laws.smt2` (`not_tag`, `not_val`, `not_h8_*`, `imp_*`, `join_*`, `meet_*`) to match the new compiled JS.
3. Update the sync checks in `verification/result-heyting-algebra/verify.mjs` to match the new compiled JS.
4. Re-run `yarn build && node verification/result-heyting-algebra/verify.mjs` and `yarn test`.
5. Only after confirming the SMT model and real-code checks accurately describe the new code, update the **Sync commit** hash at the top of this file, in `heyting_laws.smt2`, and in the `git diff` command in Step 1.

## Scope and assumptions

- **Verified exhaustively (Z3 `QF_LIA`):**
  - `Bounded_Distributive_Lattice` laws under strict equality over arbitrary finite chain sub-algebras (`n_ok >= 0, n_err >= 0`).
  - `Heyting_Algebra` strict `pseudocomplement`, `Quasireflexive_Ord` `relative_pseudocomplement`, and strict lattice antitonicity of `not` for arbitrary chain sub-algebras (`n_ok >= 0, n_err >= 0`).
  - `Involutive_Heyting_Algebra` strict `involution` for 2-element (`Bool`) sub-algebras and `Quasireflexive_Eq` `involution` + `Boolean_Algebra.excluded_middle` for arbitrary chain sub-algebras (`n_ok >= 0, n_err >= 0`).
  - Nested `H8 = Heyting_Algebra(H4, H4)` with inner `Quasireflexive_Eq`: strict `pseudocomplement`, `Quasireflexive_Ord` `relative_pseudocomplement`, `Quasireflexive_Eq` `excluded_middle`, `Result.Eq(H4, H4)` `involution`, and strict lattice antitonicity of `not`.
- **Verified by real-code execution (`verify.mjs`):**
  - Exhaustive check of all 64 triples of `H4 = Heyting_Algebra(Bool, Bool)`, all 512 triples of nested `H8 = Heyting_Algebra(H4, H4)`, all 216 triples of 3-element chain `H6 = Heyting_Algebra(Chain3, Chain3)`, and all 512 triples of 4-element non-chain diamond `HDiamond = Heyting_Algebra(Diamond4, Diamond4)`.
- **Not covered:**
  - Strict-equality `excluded_middle` (fails even on 2-element `Bool`, because `Many_Valued_Logic` intentionally uses `Quasireflexive_Eq`) and strict-equality `involution` for sub-algebras with `> 2` distinct elements.
  - Other `Bastet_Result` functors (`Monad`, `Extend`, `Traversable`, `Bitraversable`).
