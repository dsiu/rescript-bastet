---
name: verify-arrayf-laws
description: "Formally verify Bastet_ArrayF (src/Bastet_ArrayF.res) Eq, Ord, and Traversable.traverse using Z3 AUFLIA unbounded-length total-order proofs, Free-Applicative AST equivalence, and real-code Traversable law checks. Use whenever editing src/Bastet_ArrayF.res or changing Array.Eq, Array.Ord, or Array.Traversable."
---

# Verify `Bastet_ArrayF` (`Eq`, `Ord`, and `Traversable.traverse`)

**Property:** For any lawful element `Ord`/`Eq` and arrays of arbitrary non-negative length, `Bastet_ArrayF.Ord.compare` is a shortlex total order consistent with `Bastet_ArrayF.Eq.eq` whose Float64 loop terminates for every valid JS array length (`0 <= length <= 2^32 - 1`), and `Bastet_ArrayF.Traversable.traverse` produces the exact same Free-Applicative AST, effect order, and Traversable laws (Identity, Composition, Naturality) as the canonical right-fold traversal.

**Harm if broken:** A subtle bug in the Float64 index loops or deferred-`pending` right-fold traversal breaks sorting/equality transitivity, reverses applicative effect or error precedence in non-commutative applicatives (`Array`, `Result`), hangs on bad lengths, or silently drops sparse-array holes.

## Coverage and sync commit

- **Sync commit:** `93e5600` (`perf(array): compare Array.Ord elements directly (#11)`)
- **Covered code:**
  - `src/Bastet_ArrayF.res` — `Traversable` (`prepend`, `finish`, `apply2`, `traverse`, lines 336–378), `Eq` (lines 383–393), and `Ord` (lines 395–415)
  - `src/Bastet_ArrayF.res.mjs` — compiled JS for `Traversable` (lines 120–165), `Eq` (lines 166–189), and `Ord` (lines 190–237)
- **Verification artifacts:**
  - `verification/arrayf-laws/arrayf_ord_eq.smt2` — Z3 `AUFLIA` unbounded-length proof of `Ord`/`Eq` total-order laws, `Eq`–`Ord` consistency, Float64 loop index exactness, and negative-length loop guard check
  - `verification/arrayf-laws/verify.mjs` — single runner combining code-to-model sync checks on `src/Bastet_ArrayF.res.mjs`, Z3 proofs, exhaustive 64,000-triple real-code `Eq`/`Ord` checks, Free-Applicative AST equivalence (`n = 0..16`), and Traversable law checks

## Step 1: Check whether your change touches covered code

Run:

```bash
git diff 93e5600 -- src/Bastet_ArrayF.res
```

If that diff is empty and your working tree has no unstaged edits to `src/Bastet_ArrayF.res`, this check does not need to be re-run. If it is non-empty, proceed to Step 2.

## Step 2: Run the verification

Requires Node.js (repo toolchain) and Z3 (`brew install z3` on macOS, `apt install z3` on Debian/Ubuntu; verified with Z3 5.4.1).

```bash
yarn build && node verification/arrayf-laws/verify.mjs
```

Runtime is ~0.07 seconds for `verify.mjs` (plus `yarn build`).

## Step 3: Interpret the output (real bug vs modeling error vs known findings)

Every line is tagged `[PASS]`, `[FINDING]`, or `[FAIL]`:

- **`[FAIL]` on `Model sync (...)`**: You intentionally changed the loop structure of `Eq.eq`, `Ord.compare`, or `Traversable.traverse` in `src/Bastet_ArrayF.res` without updating `arrayf_ord_eq.smt2` and `verify.mjs`. This is a **modeling drift** error — update the model and sync regexes to match the new compiled JS, then re-run.
- **`[FAIL]` on `Z3: Ord.compare ...` or `Z3: Eq.eq ...` or `Z3: Float64 ...`**: A previously proven unbounded-length property broke. Inspect the Z3 output and trace it against `src/Bastet_ArrayF.res.mjs`. This is a **real bug** unless the SMT model was edited incorrectly.
- **`[FAIL]` on `Real code: Eq & Ord ...` or `Real code: Traversable ...`**: The compiled `src/Bastet_ArrayF.res.mjs` broke an `Eq`/`Ord` law, diverged from the canonical right-fold Free-Applicative AST or effect order, or violated a Traversable law on dense arrays. This is a **real bug** in your change.
- **`[FINDING]` on `Z3: Eq/Ord loop guard ...` and `Real code: Traversable Identity law breaks on sparse array [, 2]`**: Two **known real findings** in the code at commit `93e5600`:
  1. **Custom `IMPL` negative-length divergence (`length = -1`):** `Eq.eq` and `Ord.compare` terminate only on `i === length` (`i == end_index`), not `i >= length`. Standard JS `Array.length` is always in `[0, 2^32 - 1]`, so `Bastet_Array` is safe, but a custom `A: IMPL` returning a negative `int` causes an infinite loop.
  2. **Sparse-array hole dropping in `Traversable.traverse`:** `Bastet_Array.Eq` and `Bastet_Array.Ord` treat an in-bounds sparse hole as `undefined` (`Eq.eq([, 2], [undefined, 2]) === true`), but `Traversable.traverse` calls `Stdlib_Array.reduceRight` (`Array.prototype.reduceRight`), which skips holes and returns `[2]` (length 1). Thus `Eq.eq(traverse(Id.pure, [, 2]), [, 2])` is `false`, breaking the Traversable Identity law on sparse arrays.

  Because of these two findings, `verify.mjs` exits with status `1` on commit `93e5600` with `11 passed, 2 finding(s), 0 failure(s)`.

## Step 4: Update the verification when changing `src/Bastet_ArrayF.res`

If your change intentionally modifies `Eq`, `Ord`, or `Traversable` in `src/Bastet_ArrayF.res`:

1. Run `yarn build` and inspect the compiled JS in `src/Bastet_ArrayF.res.mjs` (lines 120–237).
2. Update `verification/arrayf-laws/arrayf_ord_eq.smt2` if `Eq.eq` or `Ord.compare` semantics or loop guards changed.
3. Update the sync checks in `verification/arrayf-laws/verify.mjs` to match the new compiled JS.
4. Re-run `yarn build && node verification/arrayf-laws/verify.mjs` and `yarn test`.
5. Only after confirming the SMT model and real-code checks accurately describe the new code, update the **Sync commit** hash at the top of this file, in `arrayf_ord_eq.smt2`, and in the `git diff` command in Step 1.

## Scope and assumptions

- **Verified exhaustively (Z3 `AUFLIA`):**
  - `Ord.compare` reflexivity, antisymmetry, transitivity, and `Eq`–`Ord` consistency for **arbitrary (unbounded) non-negative array lengths**, assuming a lawful element `O: ORD`.
  - Float64 loop index exactness (`0 <= length < 2^53`) for all valid JS array lengths `[0, 2^32 - 1]`.
  - Termination guard analysis for arbitrary signed 32-bit `length` from a custom `A: IMPL` (exposes Finding 1 at `length = -1`).
- **Verified by real-code execution (`verify.mjs`):**
  - Exhaustive `Eq` and `Ord` total-order and consistency checks over all 40 arrays (64,000 triples) of length `0..3` over `{0, 1, 2}`.
  - Exact Free-Applicative AST, `pure`/`apply` count, and left-to-right leaf-order equivalence of `Traversable.traverse` with the canonical right-fold for lengths `n = 0..16`.
  - Traversable Identity (dense), Composition (`Array ∘ Option`), Naturality (`Option -> Array`), and non-commutative `Result` left-to-right error precedence.
  - Sparse-array Identity law check on `[, 2]` (exposes Finding 2).
- **Not covered:**
  - `Bastet_ArrayF.zip_with`, `Unfoldable.unfold`, `Extend.extend`, and `Foldable`.
  - Hostile getters/Proxies mutating an array mid-traversal or mid-comparison.
  - Unlawful element `O: ORD` instances (e.g., `Float.Ord` with `NaN`).
