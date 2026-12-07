#!/usr/bin/env node
// Formal verification runner for Bastet_Date (src/Bastet_Date.res -> src/Bastet_Date.res.mjs).
// Combines:
//   1. Code-to-model sync checks on src/Bastet_Date.res.mjs
//   2. Z3 QF_LIA exact ECMA-262 Date model checks
//   3. Real-code replay on Date.Ord, Date.Monoid, Date.Semigroup, and Date.Medial_Magma

import { execFileSync } from "node:child_process";
import { readFileSync } from "node:fs";
import { dirname, resolve } from "node:path";
import { fileURLToPath } from "node:url";

import * as Bastet_Date from "../../src/Bastet_Date.res.mjs";
import * as Bastet_Verify from "../../src/Bastet_Verify.res.mjs";

const __dirname = dirname(fileURLToPath(import.meta.url));
const repoRoot = resolve(__dirname, "../..");
const compiledPath = resolve(repoRoot, "src/Bastet_Date.res.mjs");
const smtPath = resolve(__dirname, "date_laws.smt2");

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
// 1. Code-to-model sync checks on src/Bastet_Date.res.mjs
// ---------------------------------------------------------------------------
const compiledSrc = readFileSync(compiledPath, "utf8");

const syncChecks = [
  {
    name: "Model sync (Date.append adds getTime() into new Date(...))",
    pattern: /function append\(a, b\) \{\s*return new Date\(a\.getTime\(\) \+ b\.getTime\(\)\);\s*\}/,
  },
  {
    name: "Model sync (Date.Eq.eq delegates getTime() to Float.Eq.eq)",
    pattern:
      /function eq\(a, b\) \{\s*return Bastet_Float\.Eq\.eq\(a\.getTime\(\), b\.getTime\(\)\);\s*\}\s*let Eq = \{\s*eq: eq\s*\};/,
  },
  {
    name: "Model sync (Date.Ord.compare orders NaN as greatest and delegates finite timestamps to Float.Ord.compare)",
    pattern:
      /function compare\(a, b\) \{[\s\S]*?Number\.isNaN\(left\)[\s\S]*?Number\.isNaN\(right\)[\s\S]*?return "equal_to";[\s\S]*?return "greater_than";[\s\S]*?return "less_than";[\s\S]*?Bastet_Float\.Ord\.compare\(left, right\);/,
  },
  {
    name: "Model sync (Date.Monoid.empty is new Date(0.0))",
    pattern: /let empty = new Date\(0\.0\);/,
  },
];

for (const check of syncChecks) {
  if (check.pattern.test(compiledSrc)) {
    pass(check.name);
  } else {
    fail(
      check.name,
      "src/Bastet_Date.res.mjs no longer matches the SMT model; update date_laws.smt2 and verify.mjs"
    );
  }
}

// ---------------------------------------------------------------------------
// 2. Z3 QF_LIA checks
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

for (const [key, label] of [
  ["CHECK_1_ORD_EQ", "Z3: Date.Ord & Date.Eq total order laws (including Invalid Date / NaN)"],
  ["CHECK_2_MONOID_IDENTITY", "Z3: Date.Monoid identity laws (including Invalid Date / NaN)"],
  ["CHECK_3_SEMIGROUP_ASSOC", "Z3: Date.Semigroup associativity on representable sums (+ Invalid Date)"],
  ["CHECK_4_MEDIAL_MAGMA", "Z3: Date.Medial_Magma bicommutativity on representable sums (+ Invalid Date)"],
]) {
  const { status, rest } = checkStatus(key);
  if (status === "unsat") {
    pass(label, "proven exhaustively (unsat)");
  } else {
    fail(label, `expected unsat, got ${status} ${rest}`);
  }
}

// ---------------------------------------------------------------------------
// 3. Real-code replay
// ---------------------------------------------------------------------------
const VOrd = Bastet_Verify.Compare.Ord(Bastet_Date.Ord);
const VMonoid = Bastet_Verify.Compare.Monoid(Bastet_Date.Monoid)(Bastet_Date.Eq);
const VSemi = Bastet_Verify.Compare.Semigroup(Bastet_Date.Semigroup)(Bastet_Date.Eq);
const VMedial = Bastet_Verify.Compare.Medial_Magma(Bastet_Date.Medial_Magma)(Bastet_Date.Eq);

{
  const samples = [
    new Date(-8.64e15),
    new Date(-1),
    new Date(-0.0),
    new Date(0),
    new Date(1),
    new Date(8.64e15),
    new Date(NaN),
  ];
  let ok = true;
  for (const a of samples) {
    if (!VOrd.reflexivity(a)) ok = false;
    if (!VMonoid.identity(a)) ok = false;
    for (const b of samples) {
      if (!VOrd.antisymmetry(a, b)) ok = false;
      for (const c of samples) {
        if (!VOrd.transitivity(a, b, c)) ok = false;
      }
    }
  }
  if (ok) {
    pass("Real code: Date.Ord and Date.Monoid.identity hold across boundary & NaN dates");
  } else {
    fail("Real code: Date.Ord or Date.Monoid.identity failed");
  }
}

{
  const dPos = new Date(5e15);
  const dNeg = new Date(-5e15);
  const assocOk = VSemi.associativity(dPos, dPos, dNeg);
  const medialOk = VMedial.bicommutativity(dPos, dPos, dNeg, dNeg);
  if (assocOk === false && medialOk === false) {
    pass(
      "Real code: Date.Semigroup & Date.Medial_Magma match documented +-8.64e15 ms intermediate overflow boundary",
      "associativity(5e15, 5e15, -5e15) === false, bicommutativity(5e15, 5e15, -5e15, -5e15) === false"
    );
  } else {
    fail(
      "Real code: Date overflow boundary behavior diverged",
      JSON.stringify({ assocOk, medialOk })
    );
  }
}

console.log(`\nSummary: ${passed} passed, ${findings} finding(s), ${failed} failure(s)`);
process.exit(failed > 0 || findings > 0 ? 1 : 0);
