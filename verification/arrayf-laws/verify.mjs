#!/usr/bin/env node
// Formal verification runner for Bastet_ArrayF (src/Bastet_ArrayF.res -> src/Bastet_ArrayF.res.mjs):
//   - Eq.eq and Ord.compare: Z3 AUFLIA unbounded-length total-order proofs + exhaustive bounded real-code checks
//   - Traversable.traverse: Free-Applicative AST isomorphism and dense Traversable laws

import { execFileSync } from "node:child_process";
import { readFileSync } from "node:fs";
import { dirname, resolve } from "node:path";
import { fileURLToPath } from "node:url";

import * as Bastet_Array from "../../src/Bastet_Array.res.mjs";
import * as Bastet_Dict from "../../src/Bastet_Dict.res.mjs";
import * as Bastet_Int from "../../src/Bastet_Int.res.mjs";
import * as Bastet_List from "../../src/Bastet_List.res.mjs";
import * as Bastet_Option from "../../src/Bastet_Option.res.mjs";
import * as Bastet_Result from "../../src/Bastet_Result.res.mjs";

const __dirname = dirname(fileURLToPath(import.meta.url));
const repoRoot = resolve(__dirname, "../..");
const compiledPath = resolve(repoRoot, "src/Bastet_ArrayF.res.mjs");
const smtPath = resolve(__dirname, "arrayf_ord_eq.smt2");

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
  const values = [];
  const pairRegex = /\(\s*(?:\([^)]*\)|[^\s()]+)\s+(?:\(-\s+(\d+)\)|(\d+))\s*\)/g;
  for (const m of str.matchAll(pairRegex)) {
    if (m[1] !== undefined) values.push(-Number(m[1]));
    else if (m[2] !== undefined) values.push(Number(m[2]));
  }
  return values;
}

// ---------------------------------------------------------------------------
// 1. Code-to-model sync checks on src/Bastet_ArrayF.res.mjs
// ---------------------------------------------------------------------------
const compiledSrc = readFileSync(compiledPath, "utf8");

const syncChecks = [
  {
    name: "Model sync (Eq.eq uses Float64 loop i = 0.0; if (i >= length) return true; _i = i + 1.0)",
    pattern:
      /let _i = 0\.0;\s*while \(true\) \{\s*let i = _i;\s*if \(i >= length\) \{\s*return true;\s*\}\s*if \(!E\.eq\(xs\[i\], ys\[i\]\)\) \{\s*return false;\s*\}\s*_i = i \+ 1\.0;/,
  },
  {
    name: "Model sync (Ord.compare checks length first, then Float64 loop i >= match returning first non-equal_to)",
    pattern:
      /if \(match < match\$1\) \{\s*return "less_than";\s*\}\s*if \(match > match\$1\) \{\s*return "greater_than";\s*\}\s*let _i = 0\.0;\s*while \(true\) \{\s*let i = _i;\s*if \(i >= match\) \{\s*return "equal_to";\s*\}\s*let ordering = O\.compare\(xs\[i\], ys\[i\]\);\s*if \(ordering !== "equal_to"\) \{\s*return ordering;\s*\}\s*_i = i \+ 1\.0;/,
  },
  {
    name: "Model sync (Traversable.traverse uses Stdlib_Array.reduceRight with deferred pending + finish)",
    pattern:
      /let pending = Stdlib_Array\.reduceRight\(xs, undefined, \(pending, x\) => \{[\s\S]*?if \(pending !== undefined\) \{\s*return apply2\(finish, pending\[0\], pending\[1\]\);\s*\} else \{\s*return A\.pure\(\[\]\);\s*\}/,
  },
  {
    name: "Model sync (Foldable.Fold_Map_Plus delegates to Default.Fold_Map_Plus.fold_map_default_right)",
    pattern:
      /let Foldable_Fold_Map_Plus = funarg => \{\s*let D = Bastet_Default\.Fold_Map_Plus\(funarg\)\(\{\s*fold_left: fold_left,\s*fold_right: fold_right\s*\}\);\s*return \{\s*fold_map: D\.fold_map_default_right\s*\};\s*\};/,
  },
  {
    name: "Model sync (Unfoldable.unfold uses tail-recursive loop and Stdlib_List.toArray(acc).toReversed())",
    pattern:
      /let unfold = \(f, init\) => \{\s*let _acc = \/\* \[\] \*\/0;\s*let _seed = init;\s*while \(true\) \{[\s\S]*?return Stdlib_List\.toArray\(acc\)\.toReversed\(\);/,
  },
];

for (const check of syncChecks) {
  if (check.pattern.test(compiledSrc)) {
    pass(check.name);
  } else {
    fail(
      check.name,
      "src/Bastet_ArrayF.res.mjs no longer matches the verified model; update arrayf_ord_eq.smt2 and verify.mjs"
    );
  }
}

// ---------------------------------------------------------------------------
// 2. Z3 AUFLIA unbounded-length proofs for Eq & Ord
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
  ["CHECK_1_ORD_REFLEXIVITY", "Z3: Ord.compare reflexivity for arbitrary length >= 0"],
  ["CHECK_2_ORD_ANTISYMMETRY", "Z3: Ord.compare antisymmetry for arbitrary length >= 0"],
  ["CHECK_3_ORD_TRANSITIVITY", "Z3: Ord.compare transitivity for arbitrary length >= 0"],
  ["CHECK_4_EQ_ORD_CONSISTENCY", "Z3: Eq.eq <-> Ord.compare == #equal_to consistency for arbitrary length >= 0"],
  ["CHECK_5_JS_LENGTH_EXACT_FLOAT64", "Z3: Float64 loop index exactness for all JS lengths [0, 2^32 - 1]"],
];

for (const [key, label] of mustBeUnsat) {
  const { status, rest } = checkStatus(key);
  if (status === "unsat") {
    pass(label, "proven exhaustively (unsat)");
  } else {
    fail(label, `expected unsat, got ${status} ${rest}`);
  }
}

// Check 6: custom IMPL negative length
{
  const { status, rest } = checkStatus("CHECK_6_CUSTOM_IMPL_NEGATIVE_LENGTH");
  if (status === "unsat") {
    pass("Z3: Eq/Ord loop terminates even for negative custom IMPL length");
  } else if (status === "sat") {
    const vals = parseSmtIntValues(rest);
    finding(
      "Z3: Eq/Ord loop guard `i === length` diverges if a custom IMPL returns negative length",
      `counterexample length = ${vals[0]} (safe for standard JS Array.length >= 0, hangs for custom IMPL with length < 0)`
    );
  } else {
    fail("Z3: custom IMPL negative length check", `unexpected Z3 output: ${status} ${rest}`);
  }
}

// ---------------------------------------------------------------------------
// 3. Exhaustive bounded real-code checks for Bastet_Array.Eq and Bastet_Array.Ord
// ---------------------------------------------------------------------------
const IntEq = Bastet_Array.Eq(Bastet_Int.Eq);
const IntOrd = Bastet_Array.Ord(Bastet_Int.Ord);

// All arrays of length 0..3 over {0, 1, 2} (40 arrays, 1,600 pairs, 64,000 triples)
const domain = [0, 1, 2];
const allArrays = [[]];
for (const a of domain) {
  allArrays.push([a]);
  for (const b of domain) {
    allArrays.push([a, b]);
    for (const c of domain) {
      allArrays.push([a, b, c]);
    }
  }
}

{
  let ok = true;
  const ordToNum = (o) => (o === "less_than" ? -1 : o === "equal_to" ? 0 : 1);
  for (const x of allArrays) {
    if (IntOrd.compare(x, x) !== "equal_to" || !IntEq.eq(x, x)) ok = false;
  }
  for (const x of allArrays) {
    for (const y of allArrays) {
      const rxy = ordToNum(IntOrd.compare(x, y));
      const ryx = ordToNum(IntOrd.compare(y, x));
      if (rxy !== -ryx) ok = false;
      if (IntEq.eq(x, y) !== (rxy === 0)) ok = false;
      for (const z of allArrays) {
        const ryz = ordToNum(IntOrd.compare(y, z));
        const rxz = ordToNum(IntOrd.compare(x, z));
        if (rxy <= 0 && ryz <= 0 && rxz > 0) ok = false;
      }
    }
  }
  if (ok) {
    pass("Real code: Eq & Ord total-order + consistency across all 40 arrays (64,000 triples) of length 0..3");
  } else {
    fail("Real code: Eq & Ord total-order + consistency failed on length 0..3 domain");
  }
}

// ---------------------------------------------------------------------------
// 4. Free-Applicative & Traversable law checks on Bastet_Array.Traversable
// ---------------------------------------------------------------------------
function makeFreeApplicative() {
  let pureCount = 0;
  let apCount = 0;
  const App = {
    map: (f, fa) => App.apply(App.pure(f), fa),
    pure: (x) => {
      pureCount += 1;
      return { tag: "pure", value: x };
    },
    apply: (ff, fa) => {
      apCount += 1;
      return { tag: "ap", fn: ff, arg: fa };
    },
  };
  function evalFree(node) {
    if (node.tag === "pure") return node.value;
    if (node.tag === "leaf") return node.value;
    return evalFree(node.fn)(evalFree(node.arg));
  }
  function collectLeaves(node, out = []) {
    if (node.tag === "leaf") out.push(node.id);
    else if (node.tag === "ap") {
      collectLeaves(node.fn, out);
      collectLeaves(node.arg, out);
    }
    return out;
  }
  return {
    App,
    leaf: (id, value) => ({ tag: "leaf", id, value }),
    evalFree,
    collectLeaves,
    counts: () => ({ pureCount, apCount }),
  };
}

// 4A. Free-Applicative equivalence with canonical right-fold for n = 0..16
{
  let ok = true;
  for (let n = 0; n <= 16; n++) {
    const xs = Array.from({ length: n }, (_, i) => i);

    const freeActual = makeFreeApplicative();
    const T = Bastet_Array.Traversable(freeActual.App);
    const actualAst = T.traverse((x) => freeActual.leaf(x, x * 10 + 1), xs);
    const actualVal = freeActual.evalFree(actualAst);
    const actualLeaves = freeActual.collectLeaves(actualAst);
    const actualCounts = freeActual.counts();

    // Canonical right-fold spec
    const freeSpec = makeFreeApplicative();
    const specAst = xs.reduceRight(
      (acc, x) =>
        freeSpec.App.apply(
          freeSpec.App.apply(
            freeSpec.App.pure((a) => (b) => [a, ...b]),
            freeSpec.leaf(x, x * 10 + 1)
          ),
          acc
        ),
      freeSpec.App.pure([])
    );
    const specVal = freeSpec.evalFree(specAst);
    const specLeaves = freeSpec.collectLeaves(specAst);
    const specCounts = freeSpec.counts();

    if (
      JSON.stringify(actualVal) !== JSON.stringify(specVal) ||
      JSON.stringify(actualLeaves) !== JSON.stringify(specLeaves) ||
      actualCounts.pureCount !== specCounts.pureCount ||
      actualCounts.apCount !== specCounts.apCount
    ) {
      ok = false;
      fail(
        `Real code: Traversable Free-Applicative equivalence at n=${n}`,
        `val=${JSON.stringify(actualVal)} vs ${JSON.stringify(specVal)}, leaves=${JSON.stringify(actualLeaves)} vs ${JSON.stringify(specLeaves)}, counts=${JSON.stringify(actualCounts)} vs ${JSON.stringify(specCounts)}`
      );
      break;
    }
  }
  if (ok) {
    pass("Real code: Traversable.traverse Free-Applicative AST & effect-order equivalence for n = 0..16");
  }
}

// 4B. Traversable Identity, Composition (Array o Option), and Naturality (Option -> Array) on dense arrays
{
  const IdApp = { map: (f, x) => f(x), pure: (x) => x, apply: (f, x) => f(x) };
  const T_Id = Bastet_Array.Traversable(IdApp);
  const T_Opt = Bastet_Array.Traversable(Bastet_Option.Applicative);
  const T_Arr = Bastet_Array.Traversable(Bastet_Array.Applicative);
  const ResApp = Bastet_Result.Applicative({});
  const T_Res = Bastet_Array.Traversable(ResApp);

  // Compose(Array, Option) Applicative
  const ComposeArrOpt = {
    map: (f, fa) => Bastet_Array.Functor.map((opt) => Bastet_Option.Functor.map(f, opt), fa),
    pure: (x) => Bastet_Array.Applicative.pure(Bastet_Option.Applicative.pure(x)),
    apply: (ff, fa) =>
      Bastet_Array.Applicative.apply(
        Bastet_Array.Functor.map((optF) => (optA) => Bastet_Option.Applicative.apply(optF, optA), ff),
        fa
      ),
  };
  const T_Compose = Bastet_Array.Traversable(ComposeArrOpt);

  let ok = true;
  const denseCases = [[], [0], [1, 2], [0, 1, 2], [1, 2, 3, 4]];

  // Identity law on dense arrays
  for (const xs of denseCases) {
    const out = T_Id.traverse(IdApp.pure, xs);
    if (!IntEq.eq(out, xs)) {
      ok = false;
      fail("Real code: Traversable Identity law (dense)", `xs=${JSON.stringify(xs)}, out=${JSON.stringify(out)}`);
    }
  }

  // Composition law: traverse_Compose(x => map(g, f(x)), xs) == map(traverse_G(g), traverse_F(f, xs))
  const fArr = (x) => (x === 0 ? [0, 1] : [x, x + 1]);
  const gOpt = (y) => (y === 2 ? undefined : y * 3);
  for (const xs of [[], [0], [1], [0, 1], [1, 2], [0, 1, 2]]) {
    const lhs = T_Compose.traverse((x) => Bastet_Array.Functor.map(gOpt, fArr(x)), xs);
    const rhs = Bastet_Array.Functor.map((ys) => T_Opt.traverse(gOpt, ys), T_Arr.traverse(fArr, xs));
    if (JSON.stringify(lhs) !== JSON.stringify(rhs)) {
      ok = false;
      fail("Real code: Traversable Composition law (Array o Option)", `xs=${JSON.stringify(xs)}, lhs=${JSON.stringify(lhs)}, rhs=${JSON.stringify(rhs)}`);
    }
  }

  // Naturality law: optToArr(traverse_Opt(f, xs)) == traverse_Arr(x => optToArr(f(x)), xs)
  const optToArr = (opt) => (opt === undefined ? [] : [opt]);
  for (const xs of [[], [0], [1, 2], [0, 2, 1], [1, 3, 4]]) {
    const lhs = optToArr(T_Opt.traverse(gOpt, xs));
    const rhs = T_Arr.traverse((x) => optToArr(gOpt(x)), xs);
    if (JSON.stringify(lhs) !== JSON.stringify(rhs)) {
      ok = false;
      fail("Real code: Traversable Naturality law (Option -> Array)", `xs=${JSON.stringify(xs)}`);
    }
  }

  // Non-commutative Result first-error order: traverse preserves left-to-right error precedence
  const resErr = T_Res.traverse((x) => (x < 0 ? { TAG: "Error", _0: `e${x}` } : { TAG: "Ok", _0: x }), [1, -2, -3]);
  if (resErr.TAG !== "Error" || resErr._0 !== "e-2") {
    ok = false;
    fail("Real code: Traversable Result left-to-right error precedence", `got ${JSON.stringify(resErr)}`);
  }

  if (ok) {
    pass("Real code: Traversable Identity (dense), Composition (Array o Option), Naturality, and Result error-order laws");
  }
}

// Foldable.Fold_Map_Plus across List.Plus, Option.Plus, Dict.Plus, and sparse arrays
{
  const toList = (arr) => {
    let acc = 0;
    for (let i = arr.length - 1; i >= 0; i -= 1) acc = { hd: arr[i], tl: acc };
    return acc;
  };
  const fromList = (xs) => {
    const out = [];
    for (let cur = xs; cur !== 0; cur = cur.tl) out.push(cur.hd);
    return out;
  };
  const FList = Bastet_Array.Foldable.Fold_Map_Plus(Bastet_List.Plus);
  const FOpt = Bastet_Array.Foldable.Fold_Map_Plus(Bastet_Option.Plus);
  const FDict = Bastet_Array.Foldable.Fold_Map_Plus(Bastet_Dict.Plus);

  const sparse = [1, , 3];
  const listOut = fromList(FList.fold_map((x) => toList([x, x * 10]), [1, 2, 3]));
  const sparseOut = fromList(FList.fold_map((x) => toList([x, x + 10]), sparse));
  const optOut = FOpt.fold_map((x) => (x % 2 === 0 ? x : undefined), [1, 4, 6]);
  const dictOut = FDict.fold_map((x) => ({ shared: x, [`k${x}`]: x * 10 }), [1, 2, 3]);

  if (
    JSON.stringify(listOut) === "[1,10,2,20,3,30]" &&
    JSON.stringify(sparseOut) === "[1,11,3,13]" &&
    optOut === 4 &&
    dictOut.shared === 1 &&
    dictOut.k3 === 30
  ) {
    pass("Real code: Array.Foldable.Fold_Map_Plus preserves order, sparse hole skipping, and left-bias");
  } else {
    fail(
      "Real code: Array.Foldable.Fold_Map_Plus mismatch",
      JSON.stringify({ listOut, sparseOut, optOut, dictOut })
    );
  }
}

// Unfoldable.unfold order and 50k stack safety
{
  const empty = Bastet_Array.Unfoldable.unfold(() => undefined, 0);
  const small = Bastet_Array.Unfoldable.unfold((n) => (n < 5 ? [n, n + 1] : undefined), 0);
  const large = Bastet_Array.Unfoldable.unfold((n) => (n < 50000 ? [n, n + 1] : undefined), 0);
  if (
    empty.length === 0 &&
    JSON.stringify(small) === "[0,1,2,3,4]" &&
    large.length === 50000 &&
    large[0] === 0 &&
    large[49999] === 49999
  ) {
    pass("Real code: Array.Unfoldable.unfold preserves exact order and 50k stack safety");
  } else {
    fail(
      "Real code: Array.Unfoldable.unfold mismatch",
      JSON.stringify({ emptyLen: empty.length, small, largeLen: large.length, first: large[0], last: large[49999] })
    );
  }
}

console.log(`\nSummary: ${passed} passed, ${findings} finding(s), ${failed} failure(s)`);
process.exit(failed > 0 || findings > 0 ? 1 : 0);
