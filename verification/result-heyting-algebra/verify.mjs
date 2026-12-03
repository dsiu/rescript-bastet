#!/usr/bin/env node
// Formal verification runner for Bastet_Result.Many_Valued_Logic
// (src/Bastet_Result.res -> src/Bastet_Result.res.mjs).
// Combines:
//   1. Code-to-model sync checks on src/Bastet_Result.res.mjs
//   2. Z3 QF_LIA exhaustive checks on 2-element (Bool) and 3-element sub-algebras
//   3. Real-code replay on H4 = Heyting_Algebra(Bool, Bool) and H8 = Heyting_Algebra(H4, H4)

import { execFileSync } from "node:child_process";
import { readFileSync } from "node:fs";
import { dirname, resolve } from "node:path";
import { fileURLToPath } from "node:url";

import * as Bastet_Result from "../../src/Bastet_Result.res.mjs";
import * as Bastet_Bool from "../../src/Bastet_Bool.res.mjs";
import * as Bastet_Verify from "../../src/Bastet_Verify.res.mjs";

const __dirname = dirname(fileURLToPath(import.meta.url));
const repoRoot = resolve(__dirname, "../..");
const compiledPath = resolve(repoRoot, "src/Bastet_Result.res.mjs");
const smtPath = resolve(__dirname, "heyting_laws.smt2");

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
// 1. Code-to-model sync checks on src/Bastet_Result.res.mjs
// ---------------------------------------------------------------------------
const compiledSrc = readFileSync(compiledPath, "utf8");

const syncChecks = [
  {
    name: "Model sync (Heyting_Algebra.not flips Ok/Error top/bottom and falls back to `return a`)",
    pattern:
      /if \(Primitive_object\.equal\(a\$p, Ok\.top\)\) \{[\s\S]*?else if \(Primitive_object\.equal\(a\$p, Ok\.bottom\)\) \{[\s\S]*?else \{\s*return a;\s*\}[\s\S]*?if \(Primitive_object\.equal\(a\$p\$1, \$\$Error\.top\)\) \{[\s\S]*?else if \(Primitive_object\.equal\(a\$p\$1, \$\$Error\.bottom\)\) \{[\s\S]*?else \{\s*return a;\s*\}/,
  },
  {
    name: "Model sync (Heyting_Algebra.implies is join(not(a), b))",
    pattern: /let implies = \(a, b\) => join\(not\(a\), b\);/,
  },
];

for (const check of syncChecks) {
  if (check.pattern.test(compiledSrc)) {
    pass(check.name);
  } else {
    fail(
      check.name,
      "src/Bastet_Result.res.mjs no longer matches the SMT model; update heyting_laws.smt2 and verify.mjs"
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

const mustBeUnsat = [
  ["CHECK_1_LATTICE_STRICT", "Z3: Bounded_Distributive_Lattice laws under strict equality (3-element sub-algebras)"],
  ["CHECK_2_HEYTING_BOOL_2ELEM", "Z3: Heyting_Algebra & Boolean_Algebra laws for 2-element (Bool) sub-algebras under Quasireflexive_Eq"],
];

for (const [key, label] of mustBeUnsat) {
  const { status, rest } = checkStatus(key);
  if (status === "unsat") {
    pass(label, "proven exhaustively (unsat)");
  } else {
    fail(label, `expected unsat, got ${status} ${rest}`);
  }
}

// Check 3: Heyting residuation for 3-element sub-algebras
{
  const { status, rest } = checkStatus("CHECK_3_HEYTING_RESIDUATION_3ELEM");
  if (status === "unsat") {
    pass("Z3: Heyting_Algebra.relative_pseudocomplement for 3-element sub-algebras");
  } else if (status === "sat") {
    finding(
      "Z3: Heyting_Algebra.relative_pseudocomplement breaks when sub-algebra has intermediate elements (> 2 values)",
      `counterexample ${rest} — fallback \`| a' => a'\` in \`not\` fails to flip intermediate Ok(mid) to Error(...)`
    );
  } else {
    fail("Z3: Heyting residuation 3-elem", `unexpected Z3 output: ${status} ${rest}`);
  }
}

// Check 4: Boolean excluded middle for 3-element sub-algebras
{
  const { status, rest } = checkStatus("CHECK_4_EXCLUDED_MIDDLE_3ELEM");
  if (status === "unsat") {
    pass("Z3: Boolean_Algebra.excluded_middle for 3-element sub-algebras");
  } else if (status === "sat") {
    finding(
      "Z3: Boolean_Algebra.excluded_middle breaks when sub-algebra has intermediate elements (> 2 values)",
      `counterexample ${rest} — fallback \`| a' => a'\` in \`not\` leaves Error(mid) as Error(mid), so join(a, not(a)) != top`
    );
  } else {
    fail("Z3: excluded middle 3-elem", `unexpected Z3 output: ${status} ${rest}`);
  }
}

// ---------------------------------------------------------------------------
// 3. Real-code exhaustive replay on H4 = Heyting_Algebra(Bool, Bool)
//    and nested H8 = Heyting_Algebra(H4, H4)
// ---------------------------------------------------------------------------
const H4 = Bastet_Result.Many_Valued_Logic.Heyting_Algebra(Bastet_Bool.Heyting_Algebra)(
  Bastet_Bool.Heyting_Algebra
);
const V4 = Bastet_Verify.Compare.Heyting_Algebra(H4)(H4);
const B4 = Bastet_Verify.Compare.Boolean_Algebra(H4)(H4);

const h4Elems = [
  { TAG: "Error", _0: false },
  { TAG: "Error", _0: true },
  { TAG: "Ok", _0: false },
  { TAG: "Ok", _0: true },
];

{
  let ok = true;
  for (const a of h4Elems) {
    if (!V4.pseudocomplement(a) || !B4.excluded_middle(a)) ok = false;
    for (const b of h4Elems) {
      for (const c of h4Elems) {
        if (!V4.relative_pseudocomplement(a, b, c)) ok = false;
      }
    }
  }
  if (ok) {
    pass("Real code: H4 = Heyting_Algebra(Bool, Bool) satisfies all Heyting & Boolean laws across all 64 triples");
  } else {
    fail("Real code: H4 = Heyting_Algebra(Bool, Bool) failed a Heyting/Boolean law");
  }
}

// Replay the 2 findings on nested H8 = Heyting_Algebra(H4, H4)
{
  const H8 = Bastet_Result.Many_Valued_Logic.Heyting_Algebra(H4)(H4);
  const V8 = Bastet_Verify.Compare.Heyting_Algebra(H8)(H8);
  const B8 = Bastet_Verify.Compare.Boolean_Algebra(H8)(H8);

  const midOk = { TAG: "Ok", _0: { TAG: "Error", _0: true } };
  const midErr = { TAG: "Error", _0: { TAG: "Error", _0: true } };
  const residOk = V8.relative_pseudocomplement(midOk, H8.bottom, H8.top);
  const exclOk = B8.excluded_middle(midErr);

  if (residOk === false && exclOk === false) {
    pass(
      "Real code: nested H8 = Heyting_Algebra(H4, H4) reproduces both Z3 findings verbatim",
      "relative_pseudocomplement(Ok(Error(true)), bottom, top) === false, excluded_middle(Error(Error(true))) === false"
    );
  } else {
    fail(
      "Real code: nested H8 diverged from Z3 findings",
      JSON.stringify({ residOk, exclOk })
    );
  }
}

console.log(`\nSummary: ${passed} passed, ${findings} finding(s), ${failed} failure(s)`);
process.exit(failed > 0 || findings > 0 ? 1 : 0);
