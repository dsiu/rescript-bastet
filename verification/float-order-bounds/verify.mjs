#!/usr/bin/env node
// Formal verification runner for Bastet_Float (src/Bastet_Float.res -> src/Bastet_Float.res.mjs).
// Combines:
//   1. Code-to-model sync checks on src/Bastet_Float.res.mjs
//   2. Z3 QF_FP exhaustive proofs over all 2^64 IEEE-754 Float64 bit patterns
//   3. Real-code replay of boundary values (incl. NaN and +/-Infinity) against Bastet_Float & Bastet_Verify

import { execFileSync } from "node:child_process";
import { readFileSync } from "node:fs";
import { dirname, resolve } from "node:path";
import { fileURLToPath } from "node:url";

import * as Bastet_Float from "../../src/Bastet_Float.res.mjs";
import * as Bastet_Verify from "../../src/Bastet_Verify.res.mjs";

const __dirname = dirname(fileURLToPath(import.meta.url));
const repoRoot = resolve(__dirname, "../..");
const compiledPath = resolve(repoRoot, "src/Bastet_Float.res.mjs");
const smtPath = resolve(__dirname, "float_laws.smt2");

let passed = 0;
let findings = 0;
let failed = 0;

function pass(label, detail = "") {
  passed += 1;
  console.log(`[PASS]    ${label}${detail ? ` — ${detail}` : ""}`);
}

function fail(label, detail = "") {
  failed += 1;
  console.log(`[FAIL]    ${label}${detail ? ` — ${detail}` : ""}`);
}

// ---------------------------------------------------------------------------
// 1. Code-to-model sync checks on src/Bastet_Float.res.mjs
// ---------------------------------------------------------------------------
const compiledSrc = readFileSync(compiledPath, "utf8");

const syncChecks = [
  {
    name: "Model sync (approximately_equal checks tolerance >= 0.0 && (a === b || Math.abs(a - b) <= tolerance))",
    pattern:
      /function approximately_equal\(tolerance, a, b\)\s*\{\s*if \(tolerance >= 0\.0\) \{\s*if \(a === b\) \{\s*return true;\s*\} else \{\s*return Math\.abs\(a - b\) <= tolerance;\s*\}\s*\} else \{\s*return false;\s*\}\s*\}/,
  },
  {
    name: "Model sync (Eq.eq handles a === b || (Number.isNaN(a) && Number.isNaN(b)))",
    pattern:
      /function eq\(a, b\)\s*\{\s*if \(a === b\) \{\s*return true;\s*\} else if \(Number\.isNaN\(a\)\) \{\s*return Number\.isNaN\(b\);\s*\} else \{\s*return false;\s*\}\s*\}\s*let Eq = \{\s*eq:\s*eq\s*\};/,
  },
  {
    name: "Model sync (Ord.compare defines total order with NaN greatest)",
    pattern:
      /function compare\(a, b\)\s*\{\s*if \(a < b\) \{\s*return "less_than";\s*\} else if \(a > b\) \{\s*return "greater_than";\s*\} else if \(a === b\) \{\s*return "equal_to";\s*\} else if \(Number\.isNaN\(a\)\) \{\s*if \(Number\.isNaN\(b\)\) \{\s*return "equal_to";\s*\} else \{\s*return "greater_than";\s*\}\s*\} else \{\s*return "less_than";\s*\}\s*\}\s*let Ord = \{\s*eq:\s*eq,\s*compare:\s*compare\s*\};/,
  },
  {
    name: "Model sync (Bounded top/bottom are Number.MAX_VALUE / -Number.MAX_VALUE)",
    pattern:
      /let top = Number\.MAX_VALUE;\s*let bottom = - Number\.MAX_VALUE;\s*let Bounded = \{\s*eq:\s*eq,\s*compare:\s*compare,\s*top:\s*top,\s*bottom:\s*bottom\s*\};/,
  },
];

for (const check of syncChecks) {
  if (check.pattern.test(compiledSrc)) {
    pass(check.name);
  } else {
    fail(
      check.name,
      "src/Bastet_Float.res.mjs no longer matches the SMT model; update float_laws.smt2 and verify.mjs"
    );
  }
}

// ---------------------------------------------------------------------------
// 2. Z3 QF_FP exhaustive checks over all 2^64 IEEE-754 Float64 bit patterns
// ---------------------------------------------------------------------------
let z3Out;
try {
  z3Out = execFileSync("z3", [smtPath], { encoding: "utf8" });
} catch (err) {
  if (err.code === "ENOENT") {
    fail("Z3 execution", "z3 binary not found on PATH (install with `brew install z3`)");
    process.exit(1);
  }
  z3Out = (err.stdout ?? "") + (err.stderr ?? "");
}

const sections = {};
let current = null;
for (const rawLine of z3Out.split(/\r?\n/)) {
  const line = rawLine.trim();
  if (!line) continue;
  if (line.startsWith("CHECK_")) {
    current = line;
    sections[current] = [];
  } else if (current) {
    sections[current].push(line);
  }
}

function checkStatus(key) {
  const lines = sections[key] ?? [];
  return { status: lines[0] ?? "missing", rest: lines.slice(1).join(" ") };
}

const mustBeUnsat = [
  ["CHECK_1_ORD_NON_NAN", "Z3: Ord + Eq total-order & consistency over all non-NaN Float64 values"],
  ["CHECK_2_ORD_ALL_FLOATS", "Z3: Ord + Eq total-order, NaN-greatest & consistency over all Float64 (incl. NaN)"],
  ["CHECK_3_BOUNDED_FINITE_ALL", "Z3: Bounded.bottom <= a <= Bounded.top over all finite Float64"],
  ["CHECK_4_BOUNDED_FINITE_POS", "Z3: Bounded.bottom <= a <= Bounded.top over all strictly positive finite Float64"],
  ["CHECK_5_APPROX_EQ_REFL_FINITE", "Z3: approximately_equal(~tolerance, a, a) for all finite Float64 and tolerance >= 0"],
  ["CHECK_6_APPROX_EQ_REFL_NON_NAN", "Z3: approximately_equal(~tolerance, a, a) for all non-NaN Float64 (incl. +/-Infinity)"],
  ["CHECK_7_APPROX_EQ_GUARDS", "Z3: approximately_equal rejects negative/NaN tolerance and NaN operands"],
];

for (const [key, label] of mustBeUnsat) {
  const { status, rest } = checkStatus(key);
  if (status === "unsat") {
    pass(label, "proven exhaustively (unsat)");
  } else {
    fail(label, `expected unsat, got ${status} ${rest}`);
  }
}

// ---------------------------------------------------------------------------
// 3. Real-code replay against src/Bastet_Float.res.mjs & Bastet_Verify
// ---------------------------------------------------------------------------
const VerifyEq = Bastet_Verify.Compare.Eq(Bastet_Float.Eq);
const VerifyOrd = Bastet_Verify.Compare.Ord(Bastet_Float.Ord);
const VerifyBounded = Bastet_Verify.Compare.Bounded(Bastet_Float.Bounded);

const allBoundaryFloats = [
  -Infinity,
  -Number.MAX_VALUE,
  -1.0,
  -Number.MIN_VALUE,
  -0.0,
  0.0,
  Number.MIN_VALUE,
  1.0,
  Number.MAX_VALUE,
  Infinity,
  NaN,
];

{
  let ok = true;
  for (const a of allBoundaryFloats) {
    if (!VerifyEq.reflexivity(a)) ok = false;
    if (!VerifyOrd.reflexivity(a)) ok = false;
    for (const b of allBoundaryFloats) {
      if (!VerifyEq.symmetry(a, b)) ok = false;
      if (!VerifyOrd.antisymmetry(a, b)) ok = false;
      if (Bastet_Float.Eq.eq(a, b) !== (Bastet_Float.Ord.compare(a, b) === "equal_to")) ok = false;
      for (const c of allBoundaryFloats) {
        if (!VerifyEq.transitivity(a, b, c)) ok = false;
        if (!VerifyOrd.transitivity(a, b, c)) ok = false;
      }
    }
  }
  if (
    Bastet_Float.Ord.compare(Infinity, NaN) !== "less_than" ||
    Bastet_Float.Ord.compare(NaN, Infinity) !== "greater_than" ||
    Bastet_Float.Ord.compare(NaN, NaN) !== "equal_to" ||
    !Bastet_Float.Eq.eq(NaN, NaN)
  ) {
    ok = false;
  }
  if (ok) {
    pass("Real code: Ord & Eq total-order and consistency on all boundary floats (incl. -0.0, +/-Infinity, NaN)");
  } else {
    fail("Real code: Ord & Eq failed on boundary floats");
  }
}

{
  let ok = true;
  for (const a of allBoundaryFloats) {
    const isBounded = VerifyBounded.bounded(a);
    if (Number.isFinite(a) ? !isBounded : isBounded) ok = false;
  }
  if (
    Bastet_Float.Bounded.bottom !== -Number.MAX_VALUE ||
    Bastet_Float.Bounded.top !== Number.MAX_VALUE
  ) {
    ok = false;
  }
  if (ok) {
    pass("Real code: Bounded brackets every finite boundary float and excludes non-finite values");
  } else {
    fail("Real code: Bounded failed on boundary floats");
  }
}

{
  let ok = true;
  for (const a of allBoundaryFloats) {
    const refl = Bastet_Float.approximately_equal(0.0, a, a);
    if (Number.isNaN(a) ? refl : !refl) ok = false;
    if (Bastet_Float.approximately_equal(-1.0, a, a)) ok = false;
    if (Bastet_Float.approximately_equal(NaN, a, a)) ok = false;
  }
  if (
    Bastet_Float.approximately_equal(0.0, Infinity, -Infinity) ||
    Bastet_Float.approximately_equal(1.0, Infinity, Number.MAX_VALUE) ||
    !Bastet_Float.approximately_equal(Infinity, Infinity, -Infinity)
  ) {
    ok = false;
  }
  if (ok) {
    pass("Real code: approximately_equal holds on +/-Infinity and finite values and rejects NaN / negative tolerance");
  } else {
    fail("Real code: approximately_equal failed on boundary floats");
  }
}

console.log(`\nSummary: ${passed} passed, ${findings} finding(s), ${failed} failure(s)`);
process.exit(failed > 0 || findings > 0 ? 1 : 0);
