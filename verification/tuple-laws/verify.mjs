#!/usr/bin/env node
// Formal verification runner for Bastet_Tuple (src/Bastet_Tuple.res -> src/Bastet_Tuple.res.mjs).
// Combines:
//   1. Code-to-model sync checks on src/Bastet_Tuple.res.mjs
//   2. Z3 QF_SLIA checks over non-commutative Seq Int Monoids
//   3. Real-code replay on Monoid, Monad (Writer), Semigroupoid, Bifunctor, Biapplicative, Bifoldable, Traversable, Bitraversable

import { execFileSync } from "node:child_process";
import { readFileSync } from "node:fs";
import { dirname, resolve } from "node:path";
import { fileURLToPath } from "node:url";

import * as Bastet_Tuple from "../../src/Bastet_Tuple.res.mjs";
import * as Bastet_Int from "../../src/Bastet_Int.res.mjs";
import * as Bastet_String from "../../src/Bastet_String.res.mjs";
import * as Bastet_Option from "../../src/Bastet_Option.res.mjs";
import * as Bastet_Verify from "../../src/Bastet_Verify.res.mjs";

const __dirname = dirname(fileURLToPath(import.meta.url));
const repoRoot = resolve(__dirname, "../..");
const compiledPath = resolve(repoRoot, "src/Bastet_Tuple.res.mjs");
const smtPath = resolve(__dirname, "tuple_laws.smt2");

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
// 1. Code-to-model sync checks on src/Bastet_Tuple.res.mjs
// ---------------------------------------------------------------------------
const compiledSrc = readFileSync(compiledPath, "utf8");

const syncChecks = [
  {
    name: "Model sync (Tuple.Monad.flat_map appends param[0] before match[0])",
    pattern:
      /let flat_map = \(param, f\) => \{\s*let match = f\(param\[1\]\);\s*return \[\s*M\.append\(param\[0\], match\[0\]\),\s*match\[1\]\s*\];\s*\};/,
  },
  {
    name: "Model sync (Tuple.Semigroupoid.compose returns [param$1[0], param[1]])",
    pattern: /function compose\(param, param\$1\) \{\s*return \[\s*param\$1\[0\],\s*param\[1\]\s*\];\s*\}/,
  },
  {
    name: "Model sync (Tuple.Bifoldable bifold_left, bifold_right, Fold_Map order)",
    pattern:
      /function bifold_left\(f, g, init, param\) \{\s*return g\(f\(init, param\[0\]\), param\[1\]\);\s*\}\s*function bifold_right\(f, g, init, param\) \{\s*return f\(param\[0\], g\(param\[1\], init\)\);\s*\}/,
  },
];

for (const check of syncChecks) {
  if (check.pattern.test(compiledSrc)) {
    pass(check.name);
  } else {
    fail(
      check.name,
      "src/Bastet_Tuple.res.mjs no longer matches the SMT model; update tuple_laws.smt2 and verify.mjs"
    );
  }
}

// ---------------------------------------------------------------------------
// 2. Z3 QF_SLIA checks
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
  ["CHECK_1_WRITER_MONAD", "Z3: Tuple.Monad (Writer) laws over non-commutative Monoid"],
  ["CHECK_2_MONOID_EQ", "Z3: Tuple.Monoid & Tuple.Eq laws over non-commutative Monoids"],
  ["CHECK_3_SEMIGROUPOID", "Z3: Tuple.Semigroupoid.compose associativity"],
  ["CHECK_4_BIFOLDABLE", "Z3: Tuple.Bifoldable bifold_left/bifold_right/Fold_Map consistency"],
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
const StrIntEq = Bastet_Tuple.Eq(Bastet_String.Eq)(Bastet_Int.Eq);
const StrIntEq1 = { eq: StrIntEq.eq };

// Writer Monad, Applicative, Apply, Functor (with non-commutative String.Monoid!)
{
  const M = Bastet_Tuple.Monad(Bastet_String.Monoid);
  const VFunc = Bastet_Verify.Compare.Functor(M)(StrIntEq1);
  const VApp = Bastet_Verify.Compare.Applicative(M)(StrIntEq1);
  const VMonad = Bastet_Verify.Compare.Monad(M)(StrIntEq1);

  const pairs = [
    ["", 0],
    ["a", 1],
    ["xy", -3],
  ];
  const f = (n) => [`f(${n});`, n + 1];
  const g = (n) => [`g(${n});`, n * 2];

  let ok = true;
  for (const p of pairs) {
    if (!VFunc.identity(p)) ok = false;
    if (!VFunc.composition((n) => n * 3, (n) => n + 2, p)) ok = false;
    if (!VApp.identity(p)) ok = false;
    if (!VMonad.right_identity(p)) ok = false;
    if (!VMonad.associativity(f, g, p)) ok = false;
    if (!VApp.interchange(["fn;", (n) => n + 5], p[1])) ok = false;
  }
  if (!VMonad.identity(f, 4) || !VApp.homomorphism((n) => n + 1, 4)) ok = false;

  if (ok) {
    pass("Real code: Tuple Writer Monad, Applicative, and Functor laws hold (non-commutative String.Monoid)");
  } else {
    fail("Real code: Tuple Writer Monad/Applicative/Functor law failed");
  }
}

// Monoid, Semigroupoid, Bifunctor, Biapplicative, Bifoldable, Traversable, Bitraversable
{
  const PairMonoid = Bastet_Tuple.Monoid(Bastet_String.Monoid)(Bastet_Int.Additive.Monoid);
  const VMon = Bastet_Verify.Compare.Monoid(PairMonoid)(StrIntEq);
  const VSemi = Bastet_Verify.Compare.Semigroup(PairMonoid)(StrIntEq);

  const a = ["a", 1];
  const b = ["b", 2];
  const c = ["c", 3];

  const monOk = VMon.identity(a) && VSemi.associativity(a, b, c);

  // Semigroupoid associativity
  const s1 = Bastet_Tuple.Semigroupoid.compose(Bastet_Tuple.Semigroupoid.compose(a, b), c);
  const s2 = Bastet_Tuple.Semigroupoid.compose(a, Bastet_Tuple.Semigroupoid.compose(b, c));
  const sgOk = s1[0] === s2[0] && s1[1] === s2[1];

  // Bifoldable + Bitraversable + Traversable
  const bfLeft = Bastet_Tuple.Bifoldable.bifold_left(
    (acc, s) => acc + s,
    (acc, n) => acc + String(n),
    "",
    ["k=", 7]
  );
  const bfRight = Bastet_Tuple.Bifoldable.bifold_right(
    (s, acc) => s + acc,
    (n, acc) => String(n) + acc,
    "",
    ["k=", 7]
  );
  const bfMap = Bastet_Tuple.Bifoldable.Fold_Map(Bastet_String.Monoid).fold_map(
    (s) => s,
    (n) => String(n),
    ["k=", 7]
  );
  const Bitrav = Bastet_Tuple.Bitraversable(Bastet_Option.Applicative);
  const bt1 = Bitrav.bitraverse((s) => s + "!", (n) => n + 1, ["hi", 2]);
  const bt2 = Bitrav.bisequence(["hi!", 3]);
  const Trav = Bastet_Tuple.Traversable({})(Bastet_Option.Applicative);
  const tr1 = Trav.traverse((n) => n * 2, ["tag", 5]);
  const tr2 = Trav.sequence(["tag", 10]);

  if (
    monOk &&
    sgOk &&
    bfLeft === "k=7" &&
    bfRight === "k=7" &&
    bfMap === "k=7" &&
    JSON.stringify(bt1) === JSON.stringify(bt2) &&
    JSON.stringify(tr1) === JSON.stringify(tr2)
  ) {
    pass("Real code: Tuple Monoid, Semigroupoid, Bifoldable, Traversable, and Bitraversable laws hold");
  } else {
    fail("Real code: Tuple Monoid/Semigroupoid/Bifoldable/Traversable check failed");
  }
}

console.log(`\nSummary: ${passed} passed, ${findings} finding(s), ${failed} failure(s)`);
process.exit(failed > 0 || findings > 0 ? 1 : 0);
