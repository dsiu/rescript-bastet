#!/usr/bin/env node
// Formal verification runner for Bastet_Int (src/Bastet_Int.res -> src/Bastet_Int.res.mjs).
// Combines:
//   1. Code-to-model sync checks on src/Bastet_Int.res.mjs
//   2. Z3 QF_BV exhaustive proofs over all 2^32 ints / 2^64 pairs
//   3. Real-code replay of boundary cases and Z3 counterexamples

import { execFileSync } from "node:child_process";
import { readFileSync } from "node:fs";
import { dirname, resolve } from "node:path";
import { fileURLToPath } from "node:url";

import * as Bastet_Int from "../../src/Bastet_Int.res.mjs";
import * as Bastet_Verify from "../../src/Bastet_Verify.res.mjs";

const __dirname = dirname(fileURLToPath(import.meta.url));
const repoRoot = resolve(__dirname, "../..");
const compiledPath = resolve(repoRoot, "src/Bastet_Int.res.mjs");
const smtPath = resolve(__dirname, "int_laws.smt2");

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

function parseSmtIntValues(str) {
  // Matches SMT-LIB2 integer values in get-value output: either `(- 2147483648)` or bare `2147483647`
  // Each pair in `((expr val) ...)` ends with the value right before `)`.
  const values = [];
  const pairRegex = /\(\s*(?:\([^)]*\)|[^\s()]+)\s+(?:\(-\s+(\d+)\)|(\d+))\s*\)/g;
  for (const m of str.matchAll(pairRegex)) {
    if (m[1] !== undefined) {
      values.push(-Number(m[1]));
    } else if (m[2] !== undefined) {
      values.push(Number(m[2]));
    }
  }
  return values;
}

// ---------------------------------------------------------------------------
// 1. Code-to-model sync checks on src/Bastet_Int.res.mjs
// ---------------------------------------------------------------------------
const compiledSrc = readFileSync(compiledPath, "utf8");

const syncChecks = [
  {
    name: "Model sync (Additive.append is prim0 + prim1 | 0)",
    pattern: /function append\(prim0, prim1\)\s*\{\s*return prim0 \+ prim1 \| 0;\s*\}/,
  },
  {
    name: "Model sync (Additive.Group.inverse is -1 * extra | 0)",
    pattern: /function inverse\(extra\)\s*\{\s*return -1 \* extra \| 0;\s*\}/,
  },
  {
    name: "Model sync (Euclidean_Ring.degree is Primitive_int.min(Pervasives.abs(a), Pervasives.max_int))",
    pattern:
      /function degree\(a\)\s*\{\s*return Primitive_int\.min\(Pervasives\.abs\(a\), Pervasives\.max_int\);\s*\}/,
  },
  {
    name: "Model sync (Euclidean_Ring.divide is Primitive_int.div)",
    pattern: /let divide = Primitive_int\.div;/,
  },
  {
    name: "Model sync (Euclidean_Ring.modulo is Primitive_int.mod_)",
    pattern: /let modulo = Primitive_int\.mod_;/,
  },
  {
    name: "Model sync (Bounded top/bottom are Pervasives.max_int / Pervasives.min_int)",
    pattern: /top:\s*Pervasives\.max_int,\s*bottom:\s*Pervasives\.min_int/,
  },
];

for (const check of syncChecks) {
  if (check.pattern.test(compiledSrc)) {
    pass(check.name);
  } else {
    fail(
      check.name,
      "src/Bastet_Int.res.mjs no longer matches the SMT model; update int_laws.smt2 and verify.mjs"
    );
  }
}

// ---------------------------------------------------------------------------
// 2. Z3 QF_BV exhaustive checks
// ---------------------------------------------------------------------------
let z3Out;
try {
  z3Out = execFileSync("z3", [smtPath], { encoding: "utf8" });
} catch (err) {
  // Z3 exits non-zero if a get-value fails after unsat, or if z3 is missing.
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

// Checks that must be UNSAT (proven)
const mustBeUnsat = [
  ["CHECK_1_ORD_BOUNDED", "Z3: Ord + Bounded laws over all 2^32 signed 32-bit ints"],
  ["CHECK_2_ADDITIVE_GROUP", "Z3: Additive.Abelian_Group laws over all 2^32 signed 32-bit ints"],
  ["CHECK_3_DIVISION_IDENTITY", "Z3: Euclidean_Ring division identity (a == q*b + r) over all 2^64 pairs (b != 0)"],
  ["CHECK_5_NON_NEGATIVE_DEGREE_EXCL_MIN_INT", "Z3: Euclidean_Ring.non_negative_degree for all a != -2147483648"],
  ["CHECK_7_REMAINDER_DEGREE_EXCL_MIN_INT", "Z3: Euclidean_Ring.remainder degree bound for all 2^64 pairs with b != 0, b != -2147483648"],
];

for (const [key, label] of mustBeUnsat) {
  const { status, rest } = checkStatus(key);
  if (status === "unsat") {
    pass(label, "proven exhaustively (unsat)");
  } else {
    fail(label, `expected unsat, got ${status} ${rest}`);
  }
}

// Check 4: non_negative_degree over all 2^32 ints
let ce4 = null;
{
  const { status, rest } = checkStatus("CHECK_4_NON_NEGATIVE_DEGREE_ALL");
  if (status === "unsat") {
    pass("Z3: Euclidean_Ring.non_negative_degree over all 2^32 ints", "proven exhaustively (unsat)");
  } else if (status === "sat") {
    const vals = parseSmtIntValues(rest);
    ce4 = { a: vals[0], deg: vals[1] };
    finding(
      "Z3: Euclidean_Ring.non_negative_degree over all 2^32 ints",
      `counterexample a = ${ce4.a}, degree(a) = ${ce4.deg} < 0 (Pervasives.abs(min_int) wraps to min_int before min(_, max_int))`
    );
  } else {
    fail("Z3: Euclidean_Ring.non_negative_degree over all 2^32 ints", `unexpected Z3 output: ${status} ${rest}`);
  }
}

// Check 6: remainder degree bound over all 2^64 pairs (b != 0)
let ce6 = null;
{
  const { status, rest } = checkStatus("CHECK_6_REMAINDER_DEGREE_ALL");
  if (status === "unsat") {
    pass("Z3: Euclidean_Ring.remainder degree bound over all 2^64 pairs (b != 0)", "proven exhaustively (unsat)");
  } else if (status === "sat") {
    const vals = parseSmtIntValues(rest);
    ce6 = { a: vals[0], b: vals[1], q: vals[2], r: vals[3], degR: vals[4], degB: vals[5] };
    finding(
      "Z3: Euclidean_Ring.remainder degree bound over all 2^64 pairs (b != 0)",
      `counterexample a = ${ce6.a}, b = ${ce6.b} -> q = ${ce6.q}, r = ${ce6.r}, degree(r) = ${ce6.degR} is NOT < degree(b) = ${ce6.degB}`
    );
  } else {
    fail("Z3: Euclidean_Ring.remainder degree bound over all 2^64 pairs (b != 0)", `unexpected Z3 output: ${status} ${rest}`);
  }
}

// ---------------------------------------------------------------------------
// 3. Real-code execution checks against src/Bastet_Int.res.mjs & Bastet_Verify
// ---------------------------------------------------------------------------
const VerifyER = Bastet_Verify.Compare.Euclidean_Ring(Bastet_Int.Euclidean_Ring)(Bastet_Int.Eq);
const VerifySemigroup = Bastet_Verify.Compare.Semigroup(Bastet_Int.Additive.Semigroup)(Bastet_Int.Eq);
const VerifyMonoid = Bastet_Verify.Compare.Monoid(Bastet_Int.Additive.Monoid)(Bastet_Int.Eq);
const VerifyGroup = Bastet_Verify.Compare.Group(Bastet_Int.Additive.Group)(Bastet_Int.Eq);
const VerifyAbelian = Bastet_Verify.Compare.Abelian_Group(Bastet_Int.Additive.Abelian_Group)(Bastet_Int.Eq);
const VerifyOrd = Bastet_Verify.Compare.Ord(Bastet_Int.Ord);
const VerifyBounded = Bastet_Verify.Compare.Bounded(Bastet_Int.Bounded);

const boundaryInts = [-2147483648, -2147483647, -2, -1, 0, 1, 2, 2147483646, 2147483647];

// Ord + Bounded + Additive.Abelian_Group on real compiled JS at boundary values
{
  let ok = true;
  for (const a of boundaryInts) {
    if (!VerifyOrd.reflexivity(a)) ok = false;
    if (!VerifyBounded.bounded(a)) ok = false;
    if (!VerifyMonoid.identity(a) || !VerifyGroup.invertibility(a)) ok = false;
  }
  for (const a of boundaryInts) {
    for (const b of boundaryInts) {
      if (!VerifyOrd.antisymmetry(a, b)) ok = false;
      if (!VerifyAbelian.commutativity(a, b)) ok = false;
      for (const c of boundaryInts) {
        if (!VerifyOrd.transitivity(a, b, c)) ok = false;
        if (!VerifySemigroup.associativity(a, b, c)) ok = false;
      }
    }
  }
  if (ok) {
    pass("Real code: Ord, Bounded & Additive.Abelian_Group at 32-bit boundary values");
  } else {
    fail("Real code: Ord, Bounded & Additive.Abelian_Group at 32-bit boundary values");
  }
}

// Euclidean_Ring division identity on real compiled JS at boundary pairs
{
  let ok = true;
  for (const a of boundaryInts) {
    for (const b of boundaryInts) {
      if (b === 0) continue;
      const q = Bastet_Int.Euclidean_Ring.divide(a, b);
      const r = Bastet_Int.Euclidean_Ring.modulo(a, b);
      const reconstructed = Bastet_Int.Euclidean_Ring.add(
        Bastet_Int.Euclidean_Ring.multiply(q, b),
        r
      );
      if (!Bastet_Int.Eq.eq(a, reconstructed)) {
        ok = false;
        fail("Real code: division identity", `failed for a=${a}, b=${b}: q=${q}, r=${r}, q*b+r=${reconstructed}`);
      }
    }
  }
  if (ok) {
    pass("Real code: Euclidean_Ring division identity (a == q*b + r) at all boundary pairs");
  }
}

// Replay Z3 counterexamples against real compiled Bastet_Int + Bastet_Verify
if (ce4) {
  const actualDeg = Bastet_Int.Euclidean_Ring.degree(ce4.a);
  const verifyResult = VerifyER.non_negative_degree(ce4.a);
  if (actualDeg === ce4.deg && verifyResult === false) {
    pass(
      "Real code: Z3 counterexample for non_negative_degree reproduces verbatim",
      `Bastet_Int.Euclidean_Ring.degree(${ce4.a}) === ${actualDeg}, Bastet_Verify.Euclidean_Ring.non_negative_degree(${ce4.a}) === false`
    );
  } else {
    fail(
      "Real code: Z3 counterexample for non_negative_degree diverged from model",
      `model had deg=${ce4.deg}, real code returned deg=${actualDeg}, verify=${verifyResult}`
    );
  }
}

if (ce6) {
  const actualQ = Bastet_Int.Euclidean_Ring.divide(ce6.a, ce6.b);
  const actualR = Bastet_Int.Euclidean_Ring.modulo(ce6.a, ce6.b);
  const actualDegR = Bastet_Int.Euclidean_Ring.degree(actualR);
  const actualDegB = Bastet_Int.Euclidean_Ring.degree(ce6.b);
  const verifyResult = VerifyER.remainder(ce6.a, ce6.b);
  if (
    actualQ === ce6.q &&
    actualR === ce6.r &&
    actualDegR === ce6.degR &&
    actualDegB === ce6.degB &&
    verifyResult === false
  ) {
    pass(
      "Real code: Z3 counterexample for remainder reproduces verbatim",
      `a=${ce6.a}, b=${ce6.b} -> q=${actualQ}, r=${actualR}, degree(r)=${actualDegR}, degree(b)=${actualDegB}, Bastet_Verify.Euclidean_Ring.remainder === false`
    );
  } else {
    fail(
      "Real code: Z3 counterexample for remainder diverged from model",
      `model=(q=${ce6.q},r=${ce6.r},degR=${ce6.degR},degB=${ce6.degB}), real=(q=${actualQ},r=${actualR},degR=${actualDegR},degB=${actualDegB},verify=${verifyResult})`
    );
  }
}

console.log(`\nSummary: ${passed} passed, ${findings} finding(s), ${failed} failure(s)`);
process.exit(failed > 0 || findings > 0 ? 1 : 0);
