---
name: verify-tuple-laws
description: "Formally verify Bastet_Tuple (src/Bastet_Tuple.res) Writer Monad, Applicative, Monoid, Eq, Semigroupoid, Bifoldable, Traversable, and Bitraversable laws over non-commutative monoids using Z3 QF_SLIA and real-code replay. Use whenever editing src/Bastet_Tuple.res."
---

# Verify `Bastet_Tuple` Algebraic Laws

**Property:** For any lawful inner monoids/functors (including non-commutative monoids), `Bastet_Tuple` satisfies `Monad` (Writer monad), `Applicative`, `Functor`, `Monoid`, `Eq`, `Semigroupoid`, `Bifoldable`, `Traversable`, and `Bitraversable` laws.

**Harm if broken:** Reversing `M.append` arguments in `Tuple.Monad.flat_map`, `Tuple.Apply.apply`, or `Bifoldable` silently corrupts log/monoid accumulation order for non-commutative monoids (such as `String` or `List`), and swapping projections in `Semigroupoid.compose` breaks composition associativity.

## Coverage and sync commit

- **Sync commit:** `505c817` (`docs(agents): add FP style, hierarchy, parity, and verification rules (#32)`)
- **Covered code:**
  - `src/Bastet_Tuple.res` — `Magma`, `Semigroup`, `Monoid`, `Functor`, `Apply`, `Applicative`, `Monad`, `Foldable`, `Traversable`, `Eq`, `Semigroupoid`, `Bifunctor`, `Biapply`, `Biapplicative`, `Bifoldable`, `Bitraversable` (lines 37–197)
  - `src/Bastet_Tuple.res.mjs` — compiled JS
- **Verification artifacts:**
  - `verification/tuple-laws/tuple_laws.smt2` — Z3 `QF_SLIA` checks over non-commutative `Seq Int` monoids
  - `verification/tuple-laws/verify.mjs` — single runner combining code-to-model sync checks, Z3 checks, and real-code replay

## Step 1: Check whether your change touches covered code

Run:

```bash
git diff 505c817 -- src/Bastet_Tuple.res
```

If that diff is empty and your working tree has no unstaged edits to `src/Bastet_Tuple.res`, this check does not need to be re-run. If it is non-empty, proceed to Step 2.

## Step 2: Run the verification

Requires Node.js (repo toolchain) and Z3 (`brew install z3` on macOS, `apt install z3` on Debian/Ubuntu; verified with Z3 5.4.1).

```bash
yarn build && node verification/tuple-laws/verify.mjs
```

Runtime is ~0.2 seconds for `verify.mjs` (plus `yarn build`).

## Step 3: Interpret the output

Every line is tagged `[PASS]` or `[FAIL]`:

- **`[FAIL]` on `Model sync (...)`**: You changed `Monad.flat_map`, `Semigroupoid.compose`, or `Bifoldable` in `src/Bastet_Tuple.res` without updating `tuple_laws.smt2` and `verify.mjs`. Update the SMT model and sync regexes to match the new compiled JS, then re-run.
- **`[FAIL]` on `Z3: ...` or `Real code: ...`**: A proven algebraic law broke. Trace the counterexample against `src/Bastet_Tuple.res.mjs`. This is a **real bug**.

Baseline output on commit `505c817`: `9 passed, 0 finding(s), 0 failure(s)` (exit status `0`).

## Step 4: Update the verification when changing `src/Bastet_Tuple.res`

1. Run `yarn build` and inspect the compiled JS in `src/Bastet_Tuple.res.mjs`.
2. Update `verification/tuple-laws/tuple_laws.smt2` and sync regexes in `verification/tuple-laws/verify.mjs` to match.
3. Re-run `yarn build && node verification/tuple-laws/verify.mjs` and `yarn test`.
4. Update the **Sync commit** hash at the top of this file, in `tuple_laws.smt2`, and in the `git diff` command in Step 1.

## Scope and assumptions

- **Verified exhaustively (Z3 `QF_SLIA`):**
  - `Tuple.Monad(M)` left/right identity and associativity over non-commutative `Seq Int`.
  - `Tuple.Monoid(First, Second)` and `Tuple.Eq` over non-commutative `Seq Int`.
  - `Tuple.Semigroupoid.compose` associativity.
  - `Tuple.Bifoldable` (`bifold_left`, `bifold_right`, `Fold_Map`) consistency over non-commutative `Seq Int`.
- **Verified by real-code execution (`verify.mjs`):**
  - Writer `Monad` / `Applicative` / `Functor` with `Bastet_String.Monoid`, `Monoid`, `Semigroupoid`, `Bifoldable`, `Traversable`, and `Bitraversable`.
- **Not covered:**
  - `Tuple.Show` formatting.
