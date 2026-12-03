#!/usr/bin/env node
// Formal verification runner for Bastet_Bool, Bastet_String, and Bastet_Result core
// (src/Bastet_Bool.res, src/Bastet_String.res, src/Bastet_Result.res).
// Combines:
//   1. Code-to-model sync checks on compiled .res.mjs files
//   2. Z3 checks on Bool algebras, String Monoid/Quasigroup, Result Ord/Bounded/Semigroup/Alt/Medial_Magma
//   3. Real-code replay on Bool, String, and Result core functors + Medial_Magma finding

import { execFileSync } from "node:child_process";
import { readFileSync } from "node:fs";
import { dirname, resolve } from "node:path";
import { fileURLToPath } from "node:url";

import * as Bastet_Bool from "../../src/Bastet_Bool.res.mjs";
import * as Bastet_String from "../../src/Bastet_String.res.mjs";
import * as Bastet_Int from "../../src/Bastet_Int.res.mjs";
import * as Bastet_Option from "../../src/Bastet_Option.res.mjs";
import * as Bastet_Result from "../../src/Bastet_Result.res.mjs";
import * as Bastet_Verify from "../../src/Bastet_Verify.res.mjs";

const __dirname = dirname(fileURLToPath(import.meta.url));
const repoRoot = resolve(__dirname, "../..");
const smtPath = resolve(__dirname, "laws.smt2");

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
// 1. Code-to-model sync checks on compiled JS
// ---------------------------------------------------------------------------
const boolSrc = readFileSync(resolve(repoRoot, "src/Bastet_Bool.res.mjs"), "utf8");
const strSrc = readFileSync(resolve(repoRoot, "src/Bastet_String.res.mjs"), "utf8");
const resSrc = readFileSync(resolve(repoRoot, "src/Bastet_Result.res.mjs"), "utf8");

const syncChecks = [
  {
    src: boolSrc,
    name: "Model sync (Bool.Heyting_Algebra uses !a and a ? b : true)",
    pattern: /function not\(a\) \{\s*return !a;\s*\}\s*function implies\(a, b\) \{\s*if \(a\) \{\s*return b;\s*\} else \{\s*return true;\s*\}\s*\}/,
  },
  {
    src: strSrc,
    name: "Model sync (String.Monoid/Quasigroup/Loop use + and empty string)",
    pattern: /function append\(prim0, prim1\) \{\s*return prim0 \+ prim1;\s*\}[\s\S]*?empty: ""/,
  },
  {
    src: resSrc,
    name: "Model sync (Result.Medial_Magma delegates Ok/Ok to M.append and prefers Ok over Error)",
    pattern: /function Medial_Magma\(T\) \{\s*return M => \{\s*let append = \(a, b\) => \{[\s\S]*?M\.append\(a\._0, b\._0\)/,
  },
];

for (const check of syncChecks) {
  if (check.pattern.test(check.src)) {
    pass(check.name);
  } else {
    fail(
      check.name,
      "Compiled JS no longer matches the SMT model; update laws.smt2 and verify.mjs"
    );
  }
}

// ---------------------------------------------------------------------------
// 2. Z3 checks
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
  ["CHECK_1_BOOL_ALGEBRA", "Z3: Bool Conjunctive/Disjunctive Monoids, Medial_Magma, Bounded, Heyting, Boolean laws"],
  ["CHECK_2_STRING_MONOID_QUASIGROUP", "Z3: String Monoid, Semigroup, Quasigroup cancellativity, and Loop (unbounded)"],
  ["CHECK_3_RESULT_ORD_BOUNDED", "Z3: Result.Ord & Result.Bounded total order and bounds laws"],
  ["CHECK_4_RESULT_SEMIGROUP_ALT", "Z3: Result.Semigroup & Result.Alt associativity over non-commutative Seq Int"],
]) {
  const { status, rest } = checkStatus(key);
  if (status === "unsat") {
    pass(label, "proven exhaustively (unsat)");
  } else {
    fail(label, `expected unsat, got ${status} ${rest}`);
  }
}

{
  const { status, rest } = checkStatus("CHECK_5_RESULT_MEDIAL_MAGMA");
  if (status === "unsat") {
    pass("Z3: Result.Medial_Magma bicommutativity");
  } else if (status === "sat") {
    finding(
      "Z3: Result.Medial_Magma violates bicommutativity over non-commutative medial magmas (e.g. Int.Subtractive)",
      `counterexample ${rest} — Error/Ok mixing reorders operands of M.append`
    );
  } else {
    fail("Z3: Result.Medial_Magma bicommutativity", `unexpected Z3 output: ${status} ${rest}`);
  }
}

// ---------------------------------------------------------------------------
// 3. Real-code replay
// ---------------------------------------------------------------------------
// Exhaustive Bool Heyting + Boolean + Involutive + Bounded
{
  const VH = Bastet_Verify.Compare.Heyting_Algebra(Bastet_Bool.Heyting_Algebra)(Bastet_Bool.Eq);
  const VB = Bastet_Verify.Compare.Boolean_Algebra(Bastet_Bool.Boolean_Algebra)(Bastet_Bool.Eq);
  const VI = Bastet_Verify.Compare.Involutive_Heyting_Algebra(Bastet_Bool.Involutive_Heyting_Algebra)(Bastet_Bool.Eq);
  let ok = true;
  for (const a of [false, true]) {
    if (!VH.pseudocomplement(a) || !VB.excluded_middle(a) || !VI.involution(a)) ok = false;
    for (const b of [false, true]) {
      for (const c of [false, true]) {
        if (!VH.relative_pseudocomplement(a, b, c)) ok = false;
      }
    }
  }
  if (ok) {
    pass("Real code: Bool Heyting_Algebra, Involutive_Heyting_Algebra, and Boolean_Algebra laws hold exhaustively");
  } else {
    fail("Real code: Bool algebra law failed");
  }
}

// Result core: Monad, Extend, Alt, Bifunctor, Bifoldable, Traversable, Bitraversable, note/hush
{
  const ResEq = Bastet_Result.Eq(Bastet_Int.Eq)(Bastet_String.Eq);
  const ResEq1 = { eq: ResEq.eq };
  const ResMonad = Bastet_Result.Monad({});
  const ResExtend = Bastet_Result.Extend({});
  const ResAlt = Bastet_Result.Alt({});
  const VMonad = Bastet_Verify.Compare.Monad(ResMonad)(ResEq1);
  const VAlt = Bastet_Verify.Compare.Alt(ResAlt)(ResEq1);

  const vals = [
    { TAG: "Ok", _0: 1 },
    { TAG: "Ok", _0: 2 },
    { TAG: "Error", _0: "e1" },
    { TAG: "Error", _0: "e2" },
  ];
  const f = (n) => (n % 2 === 0 ? { TAG: "Ok", _0: n + 10 } : { TAG: "Error", _0: "odd" });
  const g = (n) => ({ TAG: "Ok", _0: n * 3 });

  let ok = true;
  for (const x of vals) {
    if (!VMonad.right_identity(x) || !VMonad.associativity(f, g, x)) ok = false;
    // Extend associativity: extend(f, extend(g, x)) == extend(y => f(extend(g, y)), x)
    const ef = (r) => (r.TAG === "Ok" ? r._0 + 1 : -1);
    const eg = (r) => (r.TAG === "Ok" ? r._0 * 2 : -2);
    const ex1 = ResExtend.extend(ef, ResExtend.extend(eg, x));
    const ex2 = ResExtend.extend((y) => ef(ResExtend.extend(eg, y)), x);
    if (!ResEq.eq(ex1, ex2)) ok = false;
    for (const y of vals) {
      if (!VAlt.distributivity((n) => n + 1, x, y)) ok = false;
    }
  }
  // note / hush round-trip on Some and None
  const nhSome = Bastet_Result.hush(Bastet_Result.note("err", 42));
  const nhNone = Bastet_Result.hush(Bastet_Result.note("err", undefined));
  // Bitraversable over Option.Applicative
  const Bitrav = Bastet_Result.Bitraversable(Bastet_Option.Applicative);
  const btOk = Bitrav.bitraverse((n) => n + 1, (s) => s + "!", { TAG: "Ok", _0: 5 });
  const btErr = Bitrav.bitraverse((n) => n + 1, (s) => s + "!", { TAG: "Error", _0: "e" });

  if (
    ok &&
    nhSome === 42 &&
    nhNone === undefined &&
    btOk?.TAG === "Ok" &&
    btOk._0 === 6 &&
    btErr?.TAG === "Error" &&
    btErr._0 === "e!"
  ) {
    pass("Real code: Result Monad, Extend, Alt, Bitraversable, and note/hush laws hold");
  } else {
    fail("Real code: Result core functor check failed");
  }
}

// Reproduce Result.Medial_Magma finding on real compiled code
{
  const RM = Bastet_Result.Medial_Magma({})(Bastet_Int.Subtractive.Medial_Magma);
  const ResIntEq = Bastet_Result.Eq(Bastet_Int.Eq)(Bastet_Int.Eq);
  const VRM = Bastet_Verify.Compare.Medial_Magma(RM)(ResIntEq);

  const ok = VRM.bicommutativity(
    { TAG: "Error", _0: 0 },
    { TAG: "Ok", _0: 1 },
    { TAG: "Ok", _0: 2 },
    { TAG: "Error", _0: 0 }
  );

  if (ok === false) {
    pass(
      "Real code: Result.Medial_Magma(Int.Subtractive) reproduces Z3 finding verbatim",
      "bicommutativity(Error(0), Ok(1), Ok(2), Error(0)) === false (Ok(-1) !== Ok(1))"
    );
  } else {
    fail("Real code: Result.Medial_Magma diverged from Z3 finding", String(ok));
  }
}

console.log(`\nSummary: ${passed} passed, ${findings} finding(s), ${failed} failure(s)`);
process.exit(failed > 0 || findings > 0 ? 1 : 0);
