#!/usr/bin/env node
// Formal verification runner for Bastet_Option (src/Bastet_Option.res -> src/Bastet_Option.res.mjs).
// Combines:
//   1. Code-to-model sync checks on src/Bastet_Option.res.mjs
//   2. Z3 QF_LIA exhaustive checks on Ord/Eq, Monoid/Semigroup, and Alt/Plus
//   3. Real-code replay on Monad, Applicative, Alternative, Traversable, and Foldable

import { execFileSync } from "node:child_process";
import { readFileSync } from "node:fs";
import { dirname, resolve } from "node:path";
import { fileURLToPath } from "node:url";

import * as Bastet_Option from "../../src/Bastet_Option.res.mjs";
import * as Bastet_Int from "../../src/Bastet_Int.res.mjs";
import * as Bastet_Verify from "../../src/Bastet_Verify.res.mjs";

const __dirname = dirname(fileURLToPath(import.meta.url));
const repoRoot = resolve(__dirname, "../..");
const compiledPath = resolve(repoRoot, "src/Bastet_Option.res.mjs");
const smtPath = resolve(__dirname, "option_laws.smt2");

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
// 1. Code-to-model sync checks on src/Bastet_Option.res.mjs
// ---------------------------------------------------------------------------
const compiledSrc = readFileSync(compiledPath, "utf8");

const syncChecks = [
  {
    name: "Model sync (Option.Ord.compare orders None < Some and delegates Some/Some to O.compare)",
    pattern:
      /function Ord\(O\) \{[\s\S]*?return O\.compare\(Primitive_option\.valFromOption\(a\), Primitive_option\.valFromOption\(b\)\);[\s\S]*?return "greater_than";[\s\S]*?return "less_than";[\s\S]*?return "equal_to";/,
  },
  {
    name: "Model sync (Option.Semigroup/Monoid reuse Option.Magma.append with None as identity)",
    pattern:
      /function Semigroup\(S\) \{[\s\S]*?S\.append\(a\$1, Primitive_option\.valFromOption\(b\)\)[\s\S]*?function Monoid\(S\) \{[\s\S]*?S\.append\(a\$1, Primitive_option\.valFromOption\(b\)\)[\s\S]*?empty: undefined/,
  },
  {
    name: "Model sync (Option.Alt.alt returns first Some or falls back to b)",
    pattern:
      /function alt\(a, b\) \{\s*if \(a !== undefined\) \{\s*return Primitive_option\.some\(Primitive_option\.valFromOption\(a\)\);\s*\} else \{\s*return b;\s*\}\s*\}/,
  },
];

for (const check of syncChecks) {
  if (check.pattern.test(compiledSrc)) {
    pass(check.name);
  } else {
    fail(
      check.name,
      "src/Bastet_Option.res.mjs no longer matches the SMT model; update option_laws.smt2 and verify.mjs"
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
  ["CHECK_1_ORD_EQ", "Z3: Option.Ord & Option.Eq total order laws"],
  ["CHECK_2_MONOID", "Z3: Option.Monoid & Option.Semigroup associativity and identity"],
  ["CHECK_3_ALT_PLUS", "Z3: Option.Alt & Option.Plus associativity and identity"],
]) {
  const { status, rest } = checkStatus(key);
  if (status === "unsat") {
    pass(label, "proven exhaustively (unsat)");
  } else {
    fail(label, `expected unsat, got ${status} ${rest}`);
  }
}

// ---------------------------------------------------------------------------
// 3. Real-code replay on Option.Monad, Alternative, Traversable
// ---------------------------------------------------------------------------
const OptIntEq = Bastet_Option.Eq(Bastet_Int.Eq);
const OptIntEq1 = { eq: OptIntEq.eq };

// Monad, Applicative, Alternative laws
{
  const VMonad = Bastet_Verify.Compare.Monad(Bastet_Option.Monad)(OptIntEq1);
  const VApp = Bastet_Verify.Compare.Applicative(Bastet_Option.Applicative)(OptIntEq1);
  const VAlt = Bastet_Verify.Compare.Alternative(Bastet_Option.Alternative)(OptIntEq1);

  const vals = [undefined, -1, 0, 1, 7];
  const f = (x) => (x % 2 === 0 ? x + 1 : undefined);
  const g = (x) => (x > 0 ? x * 2 : undefined);
  const fns = [undefined, (x) => x + 1, (x) => x * 3];

  let ok = true;
  for (const m of vals) {
    if (!VMonad.right_identity(m)) ok = false;
    if (!VMonad.associativity(f, g, m)) ok = false;
    if (!VApp.identity(m)) ok = false;
    if (!VAlt.annihilation(m)) ok = false;
    if (m !== undefined) {
      if (!VMonad.identity(f, m)) ok = false;
      if (!VApp.homomorphism((x) => x + 1, m)) ok = false;
      for (const fn of fns) {
        if (!VApp.interchange(fn, m)) ok = false;
      }
    }
    for (const fn1 of fns) {
      for (const fn2 of fns) {
        if (!VAlt.distributivity(fn1, fn2, m)) ok = false;
      }
    }
  }
  if (ok) {
    pass("Real code: Option Monad, Applicative, and Alternative laws hold across test domain");
  } else {
    fail("Real code: Option Monad, Applicative, or Alternative law failed");
  }
}

// Traversable sequence/traverse consistency over Option.Applicative
{
  const Trav = Bastet_Option.Traversable(Bastet_Option.Applicative);
  const samples = [undefined, 0, 1, 2];
  const f = (x) => (x === 0 ? undefined : x + 10);
  let ok = true;
  for (const x of samples) {
    const t = Trav.traverse(f, x);
    const s = Trav.sequence(Bastet_Option.Functor.map(f, x));
    if (JSON.stringify(t) !== JSON.stringify(s)) ok = false;
  }
  if (ok) {
    pass("Real code: Option.Traversable traverse(f, x) === sequence(map(f, x))");
  } else {
    fail("Real code: Option.Traversable traverse/sequence mismatch");
  }
}

// Ensure unlawful Option.Quasigroup and Option.Loop are not exposed
{
  if (Bastet_Option.Quasigroup === undefined && Bastet_Option.Loop === undefined) {
    pass("Real code: unlawful Option.Quasigroup and Option.Loop are not exposed");
  } else {
    fail(
      "Real code: unlawful Option.Quasigroup or Option.Loop is still exported",
      JSON.stringify({
        Quasigroup: typeof Bastet_Option.Quasigroup,
        Loop: typeof Bastet_Option.Loop,
      })
    );
  }
}

console.log(`\nSummary: ${passed} passed, ${findings} finding(s), ${failed} failure(s)`);
process.exit(failed > 0 || findings > 0 ? 1 : 0);
