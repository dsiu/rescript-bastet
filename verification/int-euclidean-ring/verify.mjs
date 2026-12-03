#!/usr/bin/env node
// Formal verification runner for Bastet_Int (src/Bastet_Int.res -> src/Bastet_Int.res.mjs).
// Combines:
//   1. Code-to-model sync checks on src/Bastet_Int.res.mjs
//   2. Z3 QF_NIA exhaustive proofs over all 2^32 ints / 2^64 pairs
//   3. Real-code replay of boundary cases and documented 32-bit min_int ceiling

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
    name: "Model sync (Euclidean_Ring.degree clamps min_int to max_int and negates < 0 with | 0)",
    pattern:
      /function degree\(a\)\s*\{\s*if \(a === bottom\) \{\s*return top;\s*\} else if \(a < 0\) \{\s*return -a \| 0;\s*\} else \{\s*return a;\s*\}\s*\}/,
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
    name: "Model sync (Bounded top/bottom are Stdlib_Int.Constants.maxValue / Stdlib_Int.Constants.minValue)",
    pattern: /let top = Stdlib_Int\.Constants\.maxValue;\s*let bottom = Stdlib_Int\.Constants\.minValue;\s*let Bounded = \{\s*eq:\s*eq,\s*compare:\s*Bastet_Interface\.unsafe_compare,\s*top:\s*top,\s*bottom:\s*bottom\s*\};/,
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
// 2. Z3 QF_NIA exhaustive checks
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
  ["CHECK_4_NON_NEGATIVE_DEGREE_ALL", "Z3: Euclidean_Ring.non_negative_degree (0 <= degree(a) <= max_int) over all 2^32 ints"],
  ["CHECK_5_REMAINDER_DEGREE_EXCL_MIN_INT", "Z3: Euclidean_Ring.remainder degree bound for all 2^64 pairs with b != 0, b != -2147483648"],
  ["CHECK_6_REMAINDER_DEGREE_MIN_INT_BOUNDARY", "Z3: Euclidean_Ring.remainder degree bound for all 2^64 pairs (b != 0) except (a = +-max_int, b = min_int)"],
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
// 3. Real-code execution checks against src/Bastet_Int.res.mjs & Bastet_Verify
// ---------------------------------------------------------------------------
const VerifyER = Bastet_Verify.Compare.Euclidean_Ring(Bastet_Int.Euclidean_Ring)(Bastet_Int.Eq);
const VerifySemigroup = Bastet_Verify.Compare.Semigroup(Bastet_Int.Additive.Semigroup)(Bastet_Int.Eq);
const VerifyMonoid = Bastet_Verify.Compare.Monoid(Bastet_Int.Additive.Monoid)(Bastet_Int.Eq);
const VerifyGroup = Bastet_Verify.Compare.Group(Bastet_Int.Additive.Group)(Bastet_Int.Eq);
const VerifyAbelian = Bastet_Verify.Compare.Abelian_Group(Bastet_Int.Additive.Abelian_Group)(Bastet_Int.Eq);
const VerifyOrd = Bastet_Verify.Compare.Ord(Bastet_Int.Ord);
const VerifyBounded = Bastet_Verify.Compare.Bounded(Bastet_Int.Bounded);

const boundaryInts = [-2147483648, -2147483647, -2147483646, -2, -1, 0, 1, 2, 2147483646, 2147483647];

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

// Euclidean_Ring.degree & non_negative_degree at 32-bit boundary values (including min_int)
{
  const minIntDeg = Bastet_Int.Euclidean_Ring.degree(-2147483648);
  let ok = minIntDeg === 2147483647;
  for (const a of boundaryInts) {
    const deg = Bastet_Int.Euclidean_Ring.degree(a);
    const expected = a === -2147483648 ? 2147483647 : Math.abs(a);
    if (deg !== expected || !VerifyER.non_negative_degree(a)) {
      ok = false;
      fail(
        "Real code: Euclidean_Ring.degree",
        `a=${a}: expected degree=${expected}, got ${deg}, non_negative_degree=${VerifyER.non_negative_degree(a)}`
      );
    }
  }
  if (ok) {
    pass(
      "Real code: Euclidean_Ring.degree & non_negative_degree at all 32-bit boundary values",
      `degree(-2147483648) === ${minIntDeg}, non_negative_degree(-2147483648) === true`
    );
  }
}

// Euclidean_Ring.remainder at boundary pairs within documented contract and at 32-bit min_int ceiling
{
  let contractOk = true;
  for (const a of boundaryInts) {
    for (const b of boundaryInts) {
      if (b === 0) continue;
      const isCeilingPair = b === -2147483648 && (a === 2147483647 || a === -2147483647);
      if (isCeilingPair) continue;
      if (!VerifyER.remainder(a, b)) {
        contractOk = false;
        fail("Real code: Euclidean_Ring.remainder", `failed for in-contract pair a=${a}, b=${b}`);
      }
    }
  }
  if (contractOk) {
    pass(
      "Real code: Euclidean_Ring.remainder holds at all in-contract boundary pairs (including b = min_int with |a| < max_int)"
    );
  }

  const ceilingPairs = [
    [2147483647, -2147483648],
    [-2147483647, -2147483648],
  ];
  let ceilingOk = true;
  for (const [a, b] of ceilingPairs) {
    const q = Bastet_Int.Euclidean_Ring.divide(a, b);
    const r = Bastet_Int.Euclidean_Ring.modulo(a, b);
    const degR = Bastet_Int.Euclidean_Ring.degree(r);
    const degB = Bastet_Int.Euclidean_Ring.degree(b);
    const verifyResult = VerifyER.remainder(a, b);
    if (!(q === 0 && r === a && degR === 2147483647 && degB === 2147483647 && verifyResult === false)) {
      ceilingOk = false;
      fail(
        "Real code: Euclidean_Ring.remainder documented 32-bit min_int ceiling diverged",
        `a=${a}, b=${b}: q=${q}, r=${r}, degR=${degR}, degB=${degB}, verify=${verifyResult}`
      );
    }
  }
  if (ceilingOk) {
    pass(
      "Real code: Euclidean_Ring.remainder matches documented 32-bit min_int ceiling at (+-max_int, min_int)",
      "degree(+-2147483647) === degree(-2147483648) === 2147483647"
    );
  }
}

console.log(`\nSummary: ${passed} passed, ${findings} finding(s), ${failed} failure(s)`);
process.exit(failed > 0 || findings > 0 ? 1 : 0);
