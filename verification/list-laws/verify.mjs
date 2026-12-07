#!/usr/bin/env node
// Formal verification runner for Bastet_List (src/Bastet_List.res -> src/Bastet_List.res.mjs).
// Combines:
//   1. Code-to-model sync checks on src/Bastet_List.res.mjs
//   2. Z3 QF_SLIA checks on Alt/Plus, Eq, Foldable order, and Traversable reverse + singleton + cons/cons4 order
//   3. Real-code replay on Functor, Apply, Applicative, Monad, Alternative, Foldable, Unfoldable, Traversable, Eq

import { execFileSync } from "node:child_process";
import { readFileSync } from "node:fs";
import { dirname, resolve } from "node:path";
import { fileURLToPath } from "node:url";

import * as Bastet_List from "../../src/Bastet_List.res.mjs";
import * as Bastet_Dict from "../../src/Bastet_Dict.res.mjs";
import * as Bastet_Int from "../../src/Bastet_Int.res.mjs";
import * as Bastet_Option from "../../src/Bastet_Option.res.mjs";
import * as Bastet_String from "../../src/Bastet_String.res.mjs";
import * as Bastet_Tuple from "../../src/Bastet_Tuple.res.mjs";
import * as Bastet_Verify from "../../src/Bastet_Verify.res.mjs";

const __dirname = dirname(fileURLToPath(import.meta.url));
const repoRoot = resolve(__dirname, "../..");
const compiledPath = resolve(repoRoot, "src/Bastet_List.res.mjs");
const smtPath = resolve(__dirname, "list_laws.smt2");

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

function toList(arr) {
  let acc = 0;
  for (let i = arr.length - 1; i >= 0; i -= 1) {
    acc = { hd: arr[i], tl: acc };
  }
  return acc;
}

function fromList(xs) {
  const out = [];
  let cur = xs;
  while (cur !== 0) {
    out.push(cur.hd);
    cur = cur.tl;
  }
  return out;
}

// ---------------------------------------------------------------------------
// 1. Code-to-model sync checks on src/Bastet_List.res.mjs
// ---------------------------------------------------------------------------
const compiledSrc = readFileSync(compiledPath, "utf8");

const syncChecks = [
  {
    name: "Model sync (List.Alt.alt is Stdlib_List.concat and Plus.empty is [])",
    pattern: /let alt = Stdlib_List\.concat;[\s\S]*?empty: \/\* \[\] \*\/0/,
  },
  {
    name: "Model sync (List.Foldable.fold_right uses Stdlib_List.toArray and Stdlib_Array.reduceRight)",
    pattern:
      /function fold_right\(f, init, xs\) \{\s*return Stdlib_Array\.reduceRight\(Stdlib_List\.toArray\(xs\), init, \(acc, x\) => f\(x, acc\)\);\s*\}/,
  },
  {
    name: "Model sync (List.Foldable.Fold_Map_Plus delegates to Default.Fold_Map_Plus.fold_map_default_right)",
    pattern:
      /function Foldable_Fold_Map_Plus\(funarg\) \{\s*let D = Bastet_Default\.Fold_Map_Plus\(funarg\)\(\{\s*fold_left: fold_left,\s*fold_right: fold_right\s*\}\);\s*return \{\s*fold_map: D\.fold_map_default_right\s*\};\s*\}/,
  },
  {
    name: "Model sync (List.Unfoldable.unfold uses tail-recursive loop and Stdlib_List.reverse(acc))",
    pattern:
      /function unfold\(f, init\) \{\s*let _acc = \/\* \[\] \*\/0;\s*let _seed = init;\s*while \(true\) \{[\s\S]*?return Stdlib_List\.reverse\(acc\);/,
  },
  {
    name: "Model sync (List.Traversable.traverse reverses xs and combines singleton, cons4 batches, and cons left-to-right)",
    pattern:
      /let cons = y => \(ys => \(\{\s*hd: y,\s*tl: ys\s*\}\)\);\s*let cons4 = a => \(b => \(c => \(d => \(ys => \(\{\s*hd: a,\s*tl: \{\s*hd: b,\s*tl: \{\s*hd: c,\s*tl: \{\s*hd: d,\s*tl: ys\s*\}\s*\}\s*\}\s*\}\)\)\)\)\);\s*let singleton = y => \(\{\s*hd: y,\s*tl: \/\* \[\] \*\/0\s*\}\);\s*let traverse = \(f, xs\) => \{\s*let match = Stdlib_List\.reverse\(xs\);\s*if \(match !== 0\) \{\s*let _acc = A\.map\(singleton, f\(match\.hd\)\);\s*let _ys = match\.tl;[\s\S]*?let fd = f\(d\);\s*let fc = f\(tl\.hd\);\s*let fb = f\(match\$1\.hd\);\s*let fa = f\(match\$2\.hd\);\s*let batch = A\.apply\(A\.apply\(A\.apply\(A\.map\(cons4, fa\), fb\), fc\), fd\);\s*_ys = match\$2\.tl;\s*_acc = A\.apply\(batch, acc\);[\s\S]*?_ys = tl;\s*_acc = A\.apply\(A\.map\(cons, f\(d\)\), acc\);[\s\S]*?return A\.pure\(\/\* \[\] \*\/0\);/,
  },
  {
    name: "Model sync (List.Eq checks length equality before Stdlib_List.equal)",
    pattern:
      /if \(Stdlib_List\.length\(xs\) === Stdlib_List\.length\(ys\)\) \{\s*return Stdlib_List\.equal\(xs, ys, E\.eq\);/,
  },
];

for (const check of syncChecks) {
  if (check.pattern.test(compiledSrc)) {
    pass(check.name);
  } else {
    fail(
      check.name,
      "src/Bastet_List.res.mjs no longer matches the SMT model; update list_laws.smt2 and verify.mjs"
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
  ["CHECK_1_ALT_PLUS_UNBOUNDED", "Z3: List.Alt & List.Plus associativity and identity (unbounded)"],
  ["CHECK_2_EQ_UNBOUNDED", "Z3: List.Eq equivalence relation (unbounded)"],
  ["CHECK_3_FOLDABLE_ORDER", "Z3: List.Foldable fold_left/fold_right order duality (non-commutative)"],
  ["CHECK_4_TRAVERSABLE_ORDER", "Z3: List.Traversable reverse + singleton + cons/cons4 preserves left-to-right element & effect order"],
  ["CHECK_5_FOLD_MAP_PLUS_EQUIV", "Z3: List.Foldable.Fold_Map_Plus right == left over List.Plus & Option.Plus"],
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
const ListIntEq = Bastet_List.Eq(Bastet_Int.Eq);
const ListIntEq1 = { eq: ListIntEq.eq };

// Functor, Apply, Applicative, Monad, Alternative
{
  const VFunc = Bastet_Verify.Compare.Functor(Bastet_List.Functor)(ListIntEq1);
  const VApp = Bastet_Verify.Compare.Applicative(Bastet_List.Applicative)(ListIntEq1);
  const VMonad = Bastet_Verify.Compare.Monad(Bastet_List.Monad)(ListIntEq1);
  const VAlt = Bastet_Verify.Compare.Alternative(Bastet_List.Alternative)(ListIntEq1);

  const lists = [toList([]), toList([1]), toList([1, 2]), toList([-1, 0, 3])];
  const f = (x) => toList([x, x + 1]);
  const g = (x) => (x % 2 === 0 ? toList([x * 10]) : toList([]));
  const fnLists = [
    toList([]),
    toList([(x) => x + 1]),
    toList([(x) => x + 1, (x) => x * 2]),
  ];

  let ok = true;
  for (const xs of lists) {
    if (!VFunc.identity(xs)) ok = false;
    if (!VFunc.composition((x) => x * 2, (x) => x + 3, xs)) ok = false;
    if (!VApp.identity(xs)) ok = false;
    if (!VMonad.right_identity(xs)) ok = false;
    if (!VMonad.associativity(f, g, xs)) ok = false;
    if (!VAlt.annihilation(xs)) ok = false;
    for (const fl1 of fnLists) {
      if (!VApp.interchange(fl1, 5)) ok = false;
      for (const fl2 of fnLists) {
        if (!VAlt.distributivity(fl1, fl2, xs)) ok = false;
      }
    }
  }
  if (!VMonad.identity(f, 3) || !VApp.homomorphism((x) => x + 1, 3)) ok = false;

  if (ok) {
    pass("Real code: List Functor, Applicative, Monad, and Alternative laws hold");
  } else {
    fail("Real code: List Functor, Applicative, Monad, or Alternative law failed");
  }
}

// Foldable non-commutative fold_left / fold_right / Fold_Map & Unfoldable
{
  const xs = toList([1, 2, 3]);
  const fl = Bastet_List.Foldable.fold_left((acc, x) => `(${acc},${x})`, "0", xs);
  const fr = Bastet_List.Foldable.fold_right((x, acc) => `(${x},${acc})`, "0", xs);
  const FoldStr = Bastet_List.Foldable.Fold_Map(Bastet_String.Monoid);
  const fm = FoldStr.fold_map((x) => String(x), xs);
  const FoldPlusList = Bastet_List.Foldable.Fold_Map_Plus(Bastet_List.Plus);
  const FoldPlusOpt = Bastet_List.Foldable.Fold_Map_Plus(Bastet_Option.Plus);
  const FoldPlusDict = Bastet_List.Foldable.Fold_Map_Plus(Bastet_Dict.Plus);
  const fmpList = fromList(FoldPlusList.fold_map((x) => toList([x, x * 10]), xs));
  const fmpOpt = FoldPlusOpt.fold_map((x) => (x >= 2 ? x : undefined), xs);
  const fmpDict = FoldPlusDict.fold_map((x) => ({ shared: x, [`k${x}`]: x * 10 }), xs);
  const largeSum = Bastet_List.Foldable.fold_right(
    (x, acc) => x + acc,
    0,
    toList(Array.from({ length: 50000 }, () => 1))
  );
  const unfolded = fromList(
    Bastet_List.Unfoldable.unfold((n) => (n < 3 ? [n, n + 1] : undefined), 0)
  );
  const largeUnfolded = fromList(
    Bastet_List.Unfoldable.unfold((n) => (n < 50000 ? [n, n + 1] : undefined), 0)
  );
  if (
    fl === "(((0,1),2),3)" &&
    fr === "(1,(2,(3,0)))" &&
    fm === "123" &&
    JSON.stringify(fmpList) === "[1,10,2,20,3,30]" &&
    fmpOpt === 2 &&
    fmpDict.shared === 1 &&
    fmpDict.k3 === 30 &&
    largeSum === 50000 &&
    JSON.stringify(unfolded) === "[0,1,2]" &&
    largeUnfolded.length === 50000 &&
    largeUnfolded[0] === 0 &&
    largeUnfolded[49999] === 49999
  ) {
    pass("Real code: List Foldable (fold_left, fold_right, Fold_Map, Fold_Map_Plus, 50k stack safety) and Unfoldable (50k stack safety) preserve exact order");
  } else {
    fail("Real code: List Foldable/Unfoldable mismatch", JSON.stringify({ fl, fr, fm, fmpList, fmpOpt, fmpDict, largeSum, unfolded, largeUnfoldedLen: largeUnfolded.length }));
  }
}

// Traversable over Option.Applicative and non-commutative Writer (Tuple.Applicative(String.Monoid))
{
  const TravOpt = Bastet_List.Traversable(Bastet_Option.Applicative);
  const WriterApp = Bastet_Tuple.Applicative(Bastet_String.Monoid);
  const TravWriter = Bastet_List.Traversable(WriterApp);

  const xs0 = toList([]);
  const xs1 = toList([1]);
  const xs = toList([1, 2, 3]);
  const xs5 = toList([1, 2, 3, 4, 5]);
  const xs6 = toList([1, 2, 3, 4, 5, 6]);
  const optOk0 = TravOpt.traverse((x) => x * 10, xs0);
  const optOk1 = TravOpt.traverse((x) => x * 10, xs1);
  const optOk = TravOpt.traverse((x) => x * 10, xs);
  const optOk5 = TravOpt.traverse((x) => x * 10, xs5);
  const optOk6 = TravOpt.traverse((x) => x * 10, xs6);
  const optNone = TravOpt.traverse((x) => (x === 2 ? undefined : x), xs);
  const writerRes0 = TravWriter.traverse((x) => [`${x}-`, x + 10], xs0);
  const writerRes1 = TravWriter.traverse((x) => [`${x}-`, x + 10], xs1);
  const writerRes = TravWriter.traverse((x) => [`${x}-`, x + 10], xs);
  const writerRes5 = TravWriter.traverse((x) => [`${x}-`, x + 10], xs5);
  const writerRes6 = TravWriter.traverse((x) => [`${x}-`, x + 10], xs6);
  const seqRes = TravWriter.sequence(Bastet_List.Functor.map((x) => [`${x}-`, x + 10], xs));

  if (
    optOk0 === 0 &&
    optOk1 !== undefined &&
    JSON.stringify(fromList(optOk1)) === "[10]" &&
    optOk !== undefined &&
    JSON.stringify(fromList(optOk)) === "[10,20,30]" &&
    optOk5 !== undefined &&
    JSON.stringify(fromList(optOk5)) === "[10,20,30,40,50]" &&
    optOk6 !== undefined &&
    JSON.stringify(fromList(optOk6)) === "[10,20,30,40,50,60]" &&
    optNone === undefined &&
    writerRes0[0] === "" &&
    writerRes0[1] === 0 &&
    writerRes1[0] === "1-" &&
    JSON.stringify(fromList(writerRes1[1])) === "[11]" &&
    writerRes[0] === "1-2-3-" &&
    JSON.stringify(fromList(writerRes[1])) === "[11,12,13]" &&
    writerRes5[0] === "1-2-3-4-5-" &&
    JSON.stringify(fromList(writerRes5[1])) === "[11,12,13,14,15]" &&
    writerRes6[0] === "1-2-3-4-5-6-" &&
    JSON.stringify(fromList(writerRes6[1])) === "[11,12,13,14,15,16]" &&
    seqRes[0] === writerRes[0] &&
    JSON.stringify(fromList(seqRes[1])) === JSON.stringify(fromList(writerRes[1]))
  ) {
    pass("Real code: List.Traversable preserves left-to-right output and non-commutative Writer effect order");
  } else {
    fail(
      "Real code: List.Traversable mismatch",
      JSON.stringify({ optOk0, optOk1, optOk, optOk5, optOk6, optNone, writerRes0, writerRes1, writerRes, writerRes5, writerRes6, seqRes })
    );
  }
}

console.log(`\nSummary: ${passed} passed, ${findings} finding(s), ${failed} failure(s)`);
process.exit(failed > 0 || findings > 0 ? 1 : 0);
