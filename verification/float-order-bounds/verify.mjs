#!/usr/bin/env node
// Formal verification runner for Bastet_Float (src/Bastet_Float.res -> src/Bastet_Float.res.mjs).
// Combines:
//   1. Code-to-model sync checks on src/Bastet_Float.res.mjs
//   2. Z3 QF_FP exhaustive proofs over all 2^64 IEEE-754 Float64 bit patterns
//   3. Real-code replay of boundary values and Z3 findings against Bastet_Float & Bastet_Verify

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

function finding(label, detail = "") {
  findings += 1;
  console.log(`[FINDING] ${label}${detail ? ` — ${detail}` : ""}`);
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
    name: "Model sync (approximately_equal is Math.abs(a - b) <= tolerance)",
    pattern: /function approximately_equal\(tolerance, a, b\)\s*\{\s*return Math\.abs\(a - b\) <= tolerance;\s*\}/,
  },
  {
    name: "Model sync (Ord.compare is Bastet_Interface.unsafe_compare)",
    pattern: /let Ord = \{\s*eq:\s*eq,\s*compare:\s*Bastet_Interface\.unsafe_compare\s*\};/,
  },
  {
    name: "Model sync (Bounded top/bottom are Number.MAX_VALUE / Number.MIN_VALUE)",
    pattern: /let top = Number\.MAX_VALUE;\s*let bottom = Number\.MIN_VALUE;\s*let Bounded = \{\s*eq:\s*eq,\s*compare:\s*Bastet_Interface\.unsafe_compare,\s*top:\s*top,\s*bottom:\s*bottom\s*\};/,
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
  ["CHECK_4_BOUNDED_FINITE_POS", "Z3: Bounded.bottom <= a <= Bounded.top over all strictly positive finite Float64"],
  ["CHECK_5_APPROX_EQ_REFL_FINITE", "Z3: approximately_equal(~tolerance, a, a) for all finite Float64 and tolerance >= 0"],
];

for (const [key, label] of mustBeUnsat) {
  const { status, rest } = checkStatus(key);
  if (status === "unsat") {
    pass(label, "proven exhaustively (unsat)");
  } else {
    fail(label, `expected unsat, got ${status} ${rest}`);
  }
}

// Check 2: Ord over all floats including NaN
{
  const { status, rest } = checkStatus("CHECK_2_ORD_ALL_FLOATS");
  if (status === "unsat") {
    pass("Z3: Ord reflexivity & antisymmetry over all Float64 (incl. NaN)");
  } else if (status === "sat") {
    finding(
      "Z3: Ord reflexivity & antisymmetry break on NaN",
      `unsafe_compare(NaN, NaN) === "greater_than" and unsafe_compare(NaN, x) === unsafe_compare(x, NaN) === "greater_than" (${rest})`
    );
  } else {
    fail("Z3: Ord over all Float64", `unexpected Z3 output: ${status} ${rest}`);
  }
}

// Check 3: Bounded over all finite floats
{
  const { status, rest } = checkStatus("CHECK_3_BOUNDED_FINITE_ALL");
  if (status === "unsat") {
    pass("Z3: Bounded.bottom <= a <= Bounded.top over all finite Float64");
  } else if (status === "sat") {
    finding(
      "Z3: Bounded.bottom (Number.MIN_VALUE = 5e-324) is above 0.0 and all negative finite floats",
      `counterexample ${rest}; Bounded.bottom <= a fails for every finite a <= 0.0`
    );
  } else {
    fail("Z3: Bounded over all finite Float64", `unexpected Z3 output: ${status} ${rest}`);
  }
}

// Check 6: approximately_equal reflexivity on non-NaN (incl. +/-Infinity)
{
  const { status, rest } = checkStatus("CHECK_6_APPROX_EQ_REFL_NON_NAN");
  if (status === "unsat") {
    pass("Z3: approximately_equal(~tolerance, a, a) for all non-NaN Float64 (incl. +/-Infinity)");
  } else if (status === "sat") {
    finding(
      "Z3: approximately_equal(~tolerance, a, a) is false for +/-Infinity",
      `counterexample ${rest} (Infinity - Infinity === NaN, Math.abs(NaN) <= tolerance is false)`
    );
  } else {
    fail("Z3: approximately_equal on non-NaN Float64", `unexpected Z3 output: ${status} ${rest}`);
  }
}

// ---------------------------------------------------------------------------
// 3. Real-code replay against src/Bastet_Float.res.mjs & Bastet_Verify
// ---------------------------------------------------------------------------
const VerifyOrd = Bastet_Verify.Compare.Ord(Bastet_Float.Ord);
const VerifyBounded = Bastet_Verify.Compare.Bounded(Bastet_Float.Bounded);

// Non-NaN boundary floats
const nonNanFloats = [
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
];

{
  let ok = true;
  for (const a of nonNanFloats) {
    if (!VerifyOrd.reflexivity(a)) ok = false;
    if (Number.isFinite(a) && !Bastet_Float.approximately_equal(0.0, a, a)) ok = false;
    for (const b of nonNanFloats) {
      if (!VerifyOrd.antisymmetry(a, b)) ok = false;
      if (Bastet_Float.Eq.eq(a, b) !== (Bastet_Float.Ord.compare(a, b) === "equal_to")) ok = false;
      for (const c of nonNanFloats) {
        if (!VerifyOrd.transitivity(a, b, c)) ok = false;
      }
    }
  }
  if (ok) {
    pass("Real code: Ord, Eq & finite approximately_equal on all non-NaN boundary floats (incl. -0.0, +/-Infinity)");
  } else {
    fail("Real code: Ord, Eq & finite approximately_equal failed on non-NaN boundary floats");
  }
}

// Replay the 3 Z3 findings directly against real compiled JS
{
  const nanRefl = VerifyOrd.reflexivity(NaN);
  const nanCmp = Bastet_Float.Ord.compare(NaN, NaN);
  const zeroBounded = VerifyBounded.bounded(0.0);
  const negBounded = VerifyBounded.bounded(-1.0);
  const infApprox = Bastet_Float.approximately_equal(0.0, Infinity, Infinity);
  const negInfApprox = Bastet_Float.approximately_equal(0.0, -Infinity, -Infinity);

  if (!nanRefl && nanCmp === "greater_than" && !zeroBounded && !negBounded && !infApprox && !negInfApprox) {
    pass(
      "Real code: all 3 Z3 findings reproduce verbatim in Bastet_Float",
      "Ord.compare(NaN,NaN)===\"greater_than\", Bounded.bounded(0.0)===false, Bounded.bounded(-1.0)===false, approximately_equal(0,Inf,Inf)===false"
    );
  } else {
    fail(
      "Real code: Z3 findings diverged from Bastet_Float",
      JSON.stringify({ nanRefl, nanCmp, zeroBounded, negBounded, infApprox, negInfApprox })
    );
  }
}

console.log(`\nSummary: ${passed} passed, ${findings} finding(s), ${failed} failure(s)`);
process.exit(failed > 0 || findings > 0 ? 1 : 0);
