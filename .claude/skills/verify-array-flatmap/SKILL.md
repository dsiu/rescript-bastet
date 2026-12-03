---
name: verify-array-flatmap
description: "Formally verify Bastet_Array.concat_chunks and Bastet_Array.flat_map (src/Bastet_Array.res) against 32-bit signed/unsigned batching arithmetic, IEEE-754 Float64 length-overflow tracking, and naive Array.concat equivalence using Z3 and real-code differential checks. Use whenever editing src/Bastet_Array.res, src/Bastet_ArrayF.res (Apply/Monad), or touching array flattening, batching, or sparse-array length handling."
---

# Verify `Bastet_Array.flat_map` and `concat_chunks`

**Property:** For every valid JavaScript array length (`0 <= count <= 2^32 - 1`) and sequence of callback chunks, `Bastet_Array.Monad.flat_map` and `concat_chunks` partition chunks into bounded 1024-element batches without index wraparound, track cumulative length in IEEE-754 Float64 without rounding error up to `4294967295.0`, and produce the exact same elements, sparse holes, and overflow behavior as `Array.reduce(xs, [], (acc, x) => Array.concat(acc, f(x)))`.

**Harm if broken:** A signed 32-bit wraparound or batching off-by-one silently drops chunks or returns `[]` instead of the flattened array, and a missing snapshot or bad overflow guard corrupts caller data when callbacks reuse arrays or approach the `2^32 - 1` JavaScript array length limit.

## Coverage and sync commit

- **Sync commit:** `93e5600` (`perf(array): compare Array.Ord elements directly (#11)`)
- **Covered code:**
  - `src/Bastet_Array.res` — `concat_chunks` (lines 15–29) and `flat_map` (lines 31–61)
  - `src/Bastet_Array.res.mjs` — compiled JavaScript for `concat_chunks` (lines 29–43) and `flat_map` (lines 45–75)
- **Verification artifacts:**
  - `verification/array-flatmap/concat_chunks.smt2` — Z3 `QF_BV` bit-vector model of `concat_chunks` (`batch_count`, `start`, `end`) over `[1025, 2^32 - 1]` and `[1025, 2^31 - 1]`
  - `verification/array-flatmap/flat_map_length.smt2` — Z3 `QF_FPBV` IEEE-754 Float64 model of `length +. Int.toFloat(chunk_length) > 4294967295.0` over `[0, 2^32 - 1]^2`
  - `verification/array-flatmap/verify.mjs` — single runner combining code-to-model sync checks, real-code differential tests against `src/Bastet_Array.res.mjs`, and Z3 proof execution

## Step 1: Check whether your change touches covered code

Run:

```bash
git diff 93e5600 -- src/Bastet_Array.res
```

If that diff is empty and your working tree has no unstaged edits to `src/Bastet_Array.res`, this check does not need to be re-run. If it is non-empty, proceed to Step 2.

## Step 2: Run the verification

Requires Node.js (repo toolchain) and Z3 (`brew install z3` on macOS, `apt install z3` on Debian/Ubuntu; verified with Z3 5.4.1).

```bash
yarn build && node verification/array-flatmap/verify.mjs
```

Runtime is ~15 seconds (`concat_chunks.smt2` takes ~0.2s, real-code differential checks take ~0.05s, `flat_map_length.smt2` takes ~15s).

## Step 3: Interpret the output (real bug vs modeling error vs known findings)

Every line is tagged `[PASS]`, `[FINDING]`, or `[FAIL]`:

- **`[FAIL]` on `Model sync (...)`**: You intentionally changed a constant in `src/Bastet_Array.res` (such as `batch_size`, the `<= 2` fast-path threshold, or `4294967295.0`) without updating the SMT models and `verify.mjs`. This is a **modeling drift** error — update the model to match the new code, then re-run.
- **`[FAIL]` on `Real code: ...`**: The compiled `src/Bastet_Array.res.mjs` diverged from the naive `Array.reduce` + `Array.concat` reference on an actual input (fast path, batch boundary, empty chunks, reused-chunk mutation, sparse holes, or `2^32 - 1` / `2^32` overflow). This is a **real bug** in your change.
- **`[FAIL]` on `Z3: ... for count <= 2^31 - 1` or `Z3: flat_map Float64 ...`**: A previously proven property broke. Read the printed counterexample values (`count`, `i`, `start`, `end`, `bc`) and trace them against `src/Bastet_Array.res.mjs`. This is a **real bug** unless you changed the compiled arithmetic without updating the `.smt2` formulas.
- **`[FINDING]` on `Z3: concat_chunks ... for count >= 2^31`**: Two **known real bugs** in the code at commit `93e5600` (kept as findings rather than weakening the property):
  1. **Batch count signed 32-bit overflow (`count >= 2^31 + 1`, e.g. `count = 3221225472`)**: ReScript compiles `(count - 1) / 1024 + 1` to `((count - 1 | 0) / 1024 | 0) + 1 | 0`, which wraps negative (`-1048575`), causing `Array.fromInitializer` to return `[]` and silently drop all chunks.
  2. **Slice `end` signed 32-bit wraparound (`count = 2^31 = 2147483648`, batch `i = 0`)**: `count - start | 0` wraps to `-2147483648`, so `min(1024, -2147483648)` is `-2147483648`, `end` is `-2147483648`, and `chunks.slice(0, -2147483648)` returns `[]`, silently dropping batch 0 (and similarly batch 2097151 wraps `end` to `-2147483648`).

  Because of these two findings, `verify.mjs` exits with status `1` on commit `93e5600` with `11 passed, 2 finding(s), 0 failure(s)`. If you fix `concat_chunks` to use float64 / unsigned arithmetic and update `concat_chunks.smt2` to match the new compiled JS, both findings will turn into `[PASS]` and `verify.mjs` will exit `0`.

## Step 4: Update the verification when changing the algorithm

If your change intentionally modifies `concat_chunks` or `flat_map`:

1. Run `yarn build` and inspect the compiled JS in `src/Bastet_Array.res.mjs` (lines 29–75).
2. Update `verification/array-flatmap/concat_chunks.smt2` (`js_batch_count`, `js_start`, `js_end`, `BATCH32`/`BATCH64`) and/or `verification/array-flatmap/flat_map_length.smt2` so every SMT expression matches the exact compiled JS operators (including every `| 0`, `<<`, or float operation).
3. Update the sync checks in `verification/array-flatmap/verify.mjs` if any constants changed.
4. Re-run `yarn build && node verification/array-flatmap/verify.mjs` and `yarn test`.
5. Only after confirming the SMT model and differential checks accurately describe the new code, update the **Sync commit** hash at the top of this file and in the `git diff` command in Step 1.

## Scope and assumptions

- **Verified exhaustively (Z3):**
  - `concat_chunks` batch count, termination (`batch_count < count`), and exact non-overlapping `[start, end)` slice partition for every `count` in `[1025, 2^31 - 1]` (proven), and over `[1025, 2^32 - 1]` (exposes the two `count >= 2^31` findings above).
  - `flat_map` Float64 length accumulation (`length +. Int.toFloat(chunk_length)`) exactness and overflow guard (`> 4294967295.0`) for every pair `(prev_len, chunk_length)` in `[0, 2^32 - 1]^2` (proven).
- **Verified by real-code differential oracle (`verify.mjs`):**
  - Exact equivalence of `Bastet_Array.Monad.flat_map` with `Array.reduce(xs, [], (acc, x) => Array.concat(acc, f(x)))` across fast-path/batch boundaries (`0..4`, `1023..1025`, `2047..2049`, `3073`), empty chunks, reused-chunk mutation, sparse holes, and `2^32 - 1` / `2^32` sparse overflow.
- **Not covered:**
  - V8 host engine limits on variadic spread (`[].concat(...chunks)`) below 1024 arguments or out-of-memory behavior.
  - Callback exceptions thrown mid-iteration or hostile getters/Proxies modifying `Array.prototype`.
  - Other `Bastet_ArrayF` functions (`Traversable.traverse`, `Eq`, `Ord`, `zip_with`).
