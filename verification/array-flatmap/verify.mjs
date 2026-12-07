#!/usr/bin/env node
// Formal verification runner for Bastet_ArrayF.Make concat_chunks and flat_map
// (src/Bastet_ArrayF.res, compiled to src/Bastet_ArrayF.res.mjs, exercised via Bastet_Array.Monad).
//
// Runs:
//   1. Code-to-model sync check against src/Bastet_ArrayF.res and src/Bastet_ArrayF.res.mjs
//   2. Real-code differential oracle against src/Bastet_Array.res.mjs
//   3. Z3 SMT-LIB2 bit-vector & IEEE-754 Float64 proofs over [0, 2^32 - 1]

import { execFileSync } from "node:child_process";
import { readFileSync } from "node:fs";
import { dirname, resolve } from "node:path";
import { fileURLToPath } from "node:url";

const __dirname = dirname(fileURLToPath(import.meta.url));
const repoRoot = resolve(__dirname, "../..");
const resPath = resolve(repoRoot, "src/Bastet_ArrayF.res");
const mjsPath = resolve(repoRoot, "src/Bastet_ArrayF.res.mjs");
const arrayMjsPath = resolve(repoRoot, "src/Bastet_Array.res.mjs");

const { Monad } = await import(arrayMjsPath);

const results = [];
let hasFailure = false;

function record(status, name, detail) {
  results.push({ status, name, detail });
  if (status === "FAIL" || status === "FINDING") {
    hasFailure = true;
  }
}

function parseHexSigned64(hex) {
  const raw = BigInt("0x" + hex.slice(2));
  return raw >= 1n << 63n ? raw - (1n << 64n) : raw;
}

function parseHexUnsigned64(hex) {
  return BigInt("0x" + hex.slice(2));
}

function parseZ3Blocks(stdout) {
  const lines = stdout.split(/\r?\n/).map((l) => l.trim()).filter(Boolean);
  const blocks = new Map();
  let current = null;
  for (const line of lines) {
    if (line.startsWith("CHECK_")) {
      current = { name: line, status: null, rawModel: [] };
      blocks.set(line, current);
    } else if (current) {
      if (line === "sat" || line === "unsat" || line === "unknown") {
        current.status = line;
      } else {
        current.rawModel.push(line);
      }
    }
  }
  return blocks;
}

function extractValues(rawLines) {
  const text = rawLines.join(" ");
  const values = {};
  const re = /\(([a-zA-Z0-9_]+)\s+(#x[0-9a-fA-F]+)\)/g;
  let m;
  while ((m = re.exec(text)) !== null) {
    values[m[1]] = m[2];
  }
  return values;
}

// ---------------------------------------------------------------------------
// 1. Code-to-model sync check
// ---------------------------------------------------------------------------
const resSource = readFileSync(resPath, "utf8");
const mjsSource = readFileSync(mjsPath, "utf8");
const syncChecks = [
  {
    label: "batch_size = 1024",
    file: "src/Bastet_ArrayF.res",
    ok: /let\s+batch_size\s*=\s*1024\b/.test(resSource),
  },
  {
    label: "fast-path threshold Array.length(xs) <= 2",
    file: "src/Bastet_ArrayF.res",
    ok: /Array\.length\(xs\)\s*<=\s*2\b/.test(resSource),
  },
  {
    label: "overflow threshold max_array_length = 4294967295.0",
    file: "src/Bastet_ArrayF.res",
    ok:
      /let\s+max_array_length\s*=\s*4294967295\.0\b/.test(resSource) &&
      /length\s*>\s*max_array_length\b/.test(resSource),
  },
  {
    label: "concat_chunks compiled Float64 batching",
    file: "src/Bastet_ArrayF.res.mjs",
    ok:
      /let\s+batch_count\s*=\s*Math\.ceil\(count\s*\/\s*1024\)\s*\|\s*0;/.test(mjsSource) &&
      /let\s+start\s*=\s*i\s*\*\s*1024;/.test(mjsSource) &&
      /let\s+end\s*=\s*Math\.min\(count,\s*start\s*\+\s*1024\);/.test(mjsSource),
  },
];

for (const check of syncChecks) {
  if (check.ok) {
    record("PASS", `Model sync (${check.label})`, `Matches ${check.file}.`);
  } else {
    record(
      "FAIL",
      `Model sync (${check.label})`,
      `${check.file} no longer matches the SMT model; inspect diff and update the model if intended.`
    );
  }
}

// ---------------------------------------------------------------------------
// 2. Real-code differential checks on compiled src/Bastet_Array.res.mjs
// ---------------------------------------------------------------------------
function refFlatMap(xs, f) {
  return xs.reduce((acc, x) => acc.concat(f(x)), []);
}

function sameArray(a, b) {
  if (a.length !== b.length) return false;
  const keysA = Object.keys(a);
  const keysB = Object.keys(b);
  if (keysA.length !== keysB.length) return false;
  for (let i = 0; i < keysA.length; i++) {
    if (keysA[i] !== keysB[i]) return false;
    if (!Object.is(a[keysA[i]], b[keysB[i]])) return false;
  }
  return true;
}

function runDiffCase(name, fn) {
  try {
    fn();
    record("PASS", `Real code: ${name}`, "Matches naive Array.reduce + Array.concat reference.");
  } catch (err) {
    record("FAIL", `Real code: ${name}`, err instanceof Error ? err.message : String(err));
  }
}

runDiffCase("fast-path & batch boundary lengths (0..4, 1023..1025, 2047..2049, 3073)", () => {
  const sizes = [0, 1, 2, 3, 4, 1023, 1024, 1025, 2047, 2048, 2049, 3073];
  for (const n of sizes) {
    const xs = Array.from({ length: n }, (_, i) => i);
    const f = (x) => (x % 3 === 0 ? [] : x % 3 === 1 ? [x] : [x, -x]);
    const actual = Monad.flat_map(xs, f);
    const expected = refFlatMap(xs, f);
    if (!sameArray(actual, expected)) {
      throw new Error(
        `Mismatch at input length ${n}: got length ${actual.length}, expected ${expected.length}.`
      );
    }
  }
});

runDiffCase("all-empty and interleaved empty chunks across batch boundary", () => {
  const xs = Array.from({ length: 1030 }, (_, i) => i);
  const allEmpty = Monad.flat_map(xs, () => []);
  if (!sameArray(allEmpty, [])) {
    throw new Error(`All-empty chunks returned length ${allEmpty.length}, expected 0.`);
  }
  const f = (x) => (x === 0 || x === 512 || x === 1024 || x === 1029 ? [x] : []);
  const actual = Monad.flat_map(xs, f);
  const expected = refFlatMap(xs, f);
  if (!sameArray(actual, expected)) {
    throw new Error(`Sparse non-empty chunks mismatch: got [${actual}], expected [${expected}].`);
  }
});

runDiffCase("chunk snapshotting when callback reuses and mutates one array", () => {
  for (const n of [2, 3, 1025]) {
    const xs = Array.from({ length: n }, (_, i) => i);
    const makeFn = () => {
      const shared = [0, 0];
      return (x) => {
        shared[0] = x;
        shared[1] = x + 10000;
        return shared;
      };
    };
    const actual = Monad.flat_map(xs, makeFn());
    const expected = refFlatMap(xs, makeFn());
    if (!sameArray(actual, expected)) {
      throw new Error(`Reused chunk mutation leaked at input length ${n}.`);
    }
  }
});

runDiffCase("sparse input holes and sparse output chunks", () => {
  const xs = [];
  xs[1] = 10;
  xs[3] = 30;
  xs.length = 5;
  const f = (x) => {
    const out = [];
    out[0] = x;
    out[2] = x + 1;
    out.length = 4;
    return out;
  };
  const actual = Monad.flat_map(xs, f);
  const expected = refFlatMap(xs, f);
  if (!sameArray(actual, expected)) {
    throw new Error(
      `Sparse array mismatch: actual keys=${JSON.stringify(Object.keys(actual))} len=${actual.length}, expected keys=${JSON.stringify(Object.keys(expected))} len=${expected.length}.`
    );
  }
});

runDiffCase("exact 2^32 - 1 sparse boundary succeeds and 2^32 overflow matches naive concat", () => {
  const half = [];
  half[0] = 1;
  half.length = 2 ** 31; // 2147483648
  const almostHalf = [];
  almostHalf[0] = 2;
  almostHalf.length = 2 ** 31 - 1; // 2147483647

  // Sum = 4294967295 = 2^32 - 1 (valid JS array length)
  const exactMax = Monad.flat_map([0, 1, 2], (i) =>
    i === 0 ? half : i === 1 ? almostHalf : []
  );
  const expectedMax = refFlatMap([0, 1, 2], (i) =>
    i === 0 ? half : i === 1 ? almostHalf : []
  );
  if (!sameArray(exactMax, expectedMax)) {
    throw new Error(
      `Exact 2^32-1 boundary mismatch: actual length=${exactMax.length}, expected length=${expectedMax.length}.`
    );
  }

  // Sum > 2^32 - 1: must match naive concat's RangeError and exact callback trace.
  const runOverflow = (impl) => {
    const visited = [];
    let errorName = null;
    try {
      impl([0, 1, 2], (i) => {
        visited.push(i);
        return i === 0 ? half : i === 1 ? half : [99];
      });
    } catch (err) {
      errorName = err instanceof Error ? err.name : String(err);
    }
    return { errorName, visited };
  };
  const actualOverflow = runOverflow(Monad.flat_map);
  const expectedOverflow = runOverflow(refFlatMap);
  if (
    actualOverflow.errorName !== expectedOverflow.errorName ||
    JSON.stringify(actualOverflow.visited) !== JSON.stringify(expectedOverflow.visited)
  ) {
    throw new Error(
      `Overflow behavior diverged: actual=${JSON.stringify(actualOverflow)}, expected=${JSON.stringify(expectedOverflow)}.`
    );
  }
});

// ---------------------------------------------------------------------------
// 3. Z3 SMT-LIB2 formal proofs
// ---------------------------------------------------------------------------
let z3Version;
try {
  z3Version = execFileSync("z3", ["--version"], { encoding: "utf8" }).trim();
} catch {
  console.error("ERROR: `z3` is not installed or not on PATH. Install with `brew install z3` (macOS) or `apt install z3` (Linux).");
  process.exit(2);
}

const concatOut = execFileSync(
  "z3",
  [resolve(__dirname, "concat_chunks.smt2")],
  { encoding: "utf8" }
);
const concatBlocks = parseZ3Blocks(concatOut);

// Check 1: Full uint32 batch_count
{
  const b = concatBlocks.get("CHECK_1_FULL_U32_BATCH_COUNT");
  if (b?.status === "unsat") {
    record("PASS", "Z3: concat_chunks batch_count over all uint32 counts (1025..2^32-1)", "Exact ceil(count / 1024) and strictly decreasing for every count.");
  } else if (b?.status === "sat") {
    const v = extractValues(b.rawModel);
    const count = parseHexUnsigned64(v.count);
    const bc = parseHexSigned64(v.bc);
    const expectedBc = parseHexUnsigned64(v.expected_bc);
    record(
      "FINDING",
      "Z3: concat_chunks batch_count overflows signed 32-bit int for count >= 2^31 + 1",
      `Counterexample: count = ${count} chunks. Compiled ((count - 1 | 0) / 1024 | 0) + 1 | 0 evaluates to ${bc} instead of ${expectedBc}. Array.fromInitializer(${bc}, ...) returns [], silently dropping all chunks.`
    );
  } else {
    record("FAIL", "Z3: concat_chunks batch_count (full uint32)", `Unexpected solver status: ${b?.status}`);
  }
}

// Check 2: Full uint32 slice bounds
{
  const b = concatBlocks.get("CHECK_2_FULL_U32_SLICE_BOUNDS");
  if (b?.status === "unsat") {
    record("PASS", "Z3: concat_chunks slice bounds over all uint32 counts (1025..2^32-1)", "Every batch slices [i*1024, min(count, (i+1)*1024)) with no wraparound.");
  } else if (b?.status === "sat") {
    const v = extractValues(b.rawModel);
    const count = parseHexUnsigned64(v.count);
    const i = parseHexUnsigned64(v.i64);
    const s = parseHexSigned64(v.s);
    const e = parseHexSigned64(v.e);
    const expE = parseHexUnsigned64(v.expected_e);
    record(
      "FINDING",
      "Z3: concat_chunks slice end wraps negative at count = 2^31 (2147483648)",
      `Counterexample: count = ${count}, batch i = ${i}. start = ${s}, compiled end = ${e} instead of ${expE} because (count - start | 0) wraps to -2147483648. chunks.slice(${s}, ${e}) resolves to chunks.slice(0, 0) = [], silently dropping batch ${i}.`
    );
  } else {
    record("FAIL", "Z3: concat_chunks slice bounds (full uint32)", `Unexpected solver status: ${b?.status}`);
  }
}

// Check 3 & 4: Signed 31-bit subrange (1025 .. 2^31 - 1)
for (const [key, label] of [
  ["CHECK_3_I32_SUBRANGE_BATCH_COUNT", "Z3: concat_chunks batch_count for count <= 2^31 - 1 (2147483647)"],
  ["CHECK_4_I32_SUBRANGE_SLICE_BOUNDS", "Z3: concat_chunks slice partition for count <= 2^31 - 1 (2147483647)"],
]) {
  const b = concatBlocks.get(key);
  if (b?.status === "unsat") {
    record("PASS", label, "PROVEN (unsat): no counterexample exists for any count in [1025, 2147483647].");
  } else {
    record("FAIL", label, `Counterexample found within signed 31-bit subrange: ${b?.rawModel.join(" ")}`);
  }
}

// Check 5: flat_map Float64 length accumulation & overflow guard
const lengthOut = execFileSync(
  "z3",
  [resolve(__dirname, "flat_map_length.smt2")],
  { encoding: "utf8" }
);
const lengthBlocks = parseZ3Blocks(lengthOut);
{
  const b = lengthBlocks.get("CHECK_5_FLAT_MAP_FLOAT64_OVERFLOW_GUARD");
  if (b?.status === "unsat") {
    record(
      "PASS",
      "Z3: flat_map Float64 length accumulation & overflow guard over all uint32 lengths",
      "PROVEN (unsat): prev_len +. Int.toFloat(chunk_length) is exact with zero rounding error and triggers > 4294967295.0 at the exact mathematical boundary for all prev_len, chunk_length in [0, 2^32 - 1]."
    );
  } else {
    record("FAIL", "Z3: flat_map Float64 overflow guard", `Unexpected status ${b?.status}: ${b?.rawModel.join(" ")}`);
  }
}

// ---------------------------------------------------------------------------
// Report
// ---------------------------------------------------------------------------
console.log(`Bastet_Array formal verification (${z3Version})`);
console.log("=".repeat(72));
for (const r of results) {
  console.log(`[${r.status}] ${r.name}`);
  console.log(`       ${r.detail}`);
}
console.log("=".repeat(72));
const passCount = results.filter((r) => r.status === "PASS").length;
const findingCount = results.filter((r) => r.status === "FINDING").length;
const failCount = results.filter((r) => r.status === "FAIL").length;
console.log(`Summary: ${passCount} passed, ${findingCount} finding(s), ${failCount} failure(s).`);

process.exit(hasFailure ? 1 : 0);
