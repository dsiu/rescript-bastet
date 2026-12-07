#!/usr/bin/env node
// Formal verification runner for Bastet_Dict (src/Bastet_Dict.res -> src/Bastet_Dict.res.mjs).
// Combines:
//   1. Code-to-model sync checks on src/Bastet_Dict.res.mjs
//   2. Z3 unbounded-key-set proofs of Alt associativity, Plus identity, Alt distributivity, Plus annihilation
//   3. Real-code checks for Apply, Traversable (including non-commutative Array aliasing),
//      __proto__ prototype-pollution/key-loss, and Plus.empty shared-mutable-singleton check

import { execFileSync } from "node:child_process";
import { readFileSync } from "node:fs";
import { dirname, resolve } from "node:path";
import { fileURLToPath } from "node:url";

import * as Bastet_Dict from "../../src/Bastet_Dict.res.mjs";
import * as Bastet_Array from "../../src/Bastet_Array.res.mjs";
import * as Bastet_List from "../../src/Bastet_List.res.mjs";
import * as Bastet_Option from "../../src/Bastet_Option.res.mjs";

const __dirname = dirname(fileURLToPath(import.meta.url));
const repoRoot = resolve(__dirname, "../..");
const compiledPath = resolve(repoRoot, "src/Bastet_Dict.res.mjs");
const smtPath = resolve(__dirname, "dict_laws.smt2");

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

function dictEqual(a, b) {
  const ka = Object.keys(a).sort();
  const kb = Object.keys(b).sort();
  if (ka.length !== kb.length) return false;
  for (let i = 0; i < ka.length; i++) {
    if (ka[i] !== kb[i]) return false;
    if (a[ka[i]] !== b[kb[i]]) return false;
  }
  return Object.getPrototypeOf(a) === Object.getPrototypeOf(b);
}

// ---------------------------------------------------------------------------
// 1. Code-to-model sync checks on src/Bastet_Dict.res.mjs
// ---------------------------------------------------------------------------
const compiledSrc = readFileSync(compiledPath, "utf8");

const syncChecks = [
  {
    name: 'Model sync (insert guards "__proto__" via Object.defineProperty, else dict[key] = value, and returns dict)',
    pattern:
      /function insert\(key, value, dict\)\s*\{\s*if \(key === "__proto__"\) \{\s*Object\.defineProperty\(dict, key, \{\s*value:\s*value,\s*writable:\s*true,\s*enumerable:\s*true,\s*configurable:\s*true\s*\}\);\s*\} else \{\s*dict\[key\] = value;\s*\}\s*return dict;\s*\}/,
  },
  {
    name: "Model sync (merge folds right into {}, then left into result)",
    pattern:
      /function merge\(left, right\)\s*\{\s*let add = \(dict, key, value\) => insert\(key, value, dict\);\s*let result = fold_left_keys\(add, \{\}, right\);\s*return fold_left_keys\(add, result, left\);\s*\}/,
  },
  {
    name: "Model sync (Functor.map folds keys into {} using insert(key, f(value), acc))",
    pattern:
      /function map\(f, a\)\s*\{\s*return fold_left_keys\(\(acc, key, value\) => insert\(key, f\(value\), acc\), \{\}, a\);\s*\}/,
  },
  {
    name: "Model sync (Plus.empty is a frozen module-level Object.freeze({}))",
    pattern:
      /let empty = Object\.freeze\(\{\}\);\s*let Plus = \{\s*map:\s*map,\s*alt:\s*merge,\s*empty:\s*empty\s*\};/,
  },
  {
    name: "Model sync (Foldable.fold_right folds Object.keys right-to-left and Fold_Map_Plus uses fold_map_default_right)",
    pattern:
      /function fold_right\(f, init, a\) \{\s*return Stdlib_Array\.reduceRight\(Object\.keys\(a\), init, \(acc, key\) => f\(a\[key\], acc\)\);\s*\}[\s\S]*?function Foldable_Fold_Map_Plus\(funarg\) \{\s*let D = Bastet_Default\.Fold_Map_Plus\(funarg\)\(\{\s*fold_left: fold_left,\s*fold_right: fold_right\s*\}\);\s*return \{\s*fold_map: D\.fold_map_default_right\s*\};\s*\}/,
  },
  {
    name: "Model sync (Traversable.traverse snapshots keys, folds rev_fxs via singleton/cons, and rebuilds dict with insert)",
    pattern:
      /let keys = Object\.keys\(a\);\s*let rev_fxs = Stdlib_Array\.reduce\(keys, \/\* \[\] \*\/0, \(acc, key\) => \(\{\s*hd: f\(a\[key\]\),\s*tl: acc\s*\}\)\);\s*if \(rev_fxs === 0\) \{\s*return A\.map\(\(\) => \(\{\}\), A\.pure\(\)\);\s*\}\s*let branches = Stdlib_List\.reduce\(rev_fxs\.tl, A\.map\(singleton, rev_fxs\.hd\), \(acc, fx\) => A\.apply\(A\.map\(cons, fx\), acc\)\);\s*return A\.map\(values => \{[\s\S]*?insert\(keys\[i\], ys\.hd, dict\);/,
  },
];

for (const check of syncChecks) {
  if (check.pattern.test(compiledSrc)) {
    pass(check.name);
  } else {
    fail(
      check.name,
      "src/Bastet_Dict.res.mjs no longer matches the verified model; update dict_laws.smt2 and verify.mjs"
    );
  }
}

// ---------------------------------------------------------------------------
// 2. Z3 unbounded-key-set proofs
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
  ["CHECK_1_ALT_ASSOCIATIVITY", "Z3: Alt associativity merge(merge(a, b), c) == merge(a, merge(b, c)) for arbitrary key sets"],
  ["CHECK_2_PLUS_IDENTITY", "Z3: Plus left & right identity merge(empty, a) == a == merge(a, empty) for arbitrary key sets"],
  ["CHECK_3_ALT_DISTRIBUTIVITY", "Z3: Alt distributivity map(f, merge(a, b)) == merge(map(f, a), map(f, b)) for arbitrary key sets"],
  ["CHECK_4_PLUS_ANNIHILATION", "Z3: Plus annihilation map(f, empty) == empty for arbitrary key sets"],
  ["CHECK_5_TRAVERSABLE_ORDER", "Z3: Traversable.traverse rev_fxs + singleton/cons preserves left-to-right value & effect order"],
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
// 3. Real-code checks: Alt, Plus, Apply, Traversable (branch isolation)
// ---------------------------------------------------------------------------
{
  const a = { x: 1, y: 2 };
  const b = { y: 20, z: 30 };
  const c = { x: 100, w: 400 };
  const f = (n) => n * 2 + 1;

  const altAssoc = dictEqual(
    Bastet_Dict.Alt.alt(Bastet_Dict.Alt.alt(a, b), c),
    Bastet_Dict.Alt.alt(a, Bastet_Dict.Alt.alt(b, c))
  );
  const altDist = dictEqual(
    Bastet_Dict.Functor.map(f, Bastet_Dict.Alt.alt(a, b)),
    Bastet_Dict.Alt.alt(Bastet_Dict.Functor.map(f, a), Bastet_Dict.Functor.map(f, b))
  );
  const plusId =
    dictEqual(Bastet_Dict.Alt.alt(Bastet_Dict.Plus.empty, a), a) &&
    dictEqual(Bastet_Dict.Alt.alt(a, Bastet_Dict.Plus.empty), a);

  // Apply associative composition: compose <$> u <*> v <*> w == u <*> (v <*> w)
  const compose = (f1) => (g1) => (x) => f1(g1(x));
  const u = { f1: (x) => x + 1, f2: (x) => x + 10 };
  const v = { g1: (x) => x * 2, g2: (x) => x * 3 };
  const w = { k1: 5, k2: 7 };
  const lhsApply = Bastet_Dict.Apply.apply(
    Bastet_Dict.Apply.apply(Bastet_Dict.Functor.map(compose, u), v),
    w
  );
  const rhsApply = Bastet_Dict.Apply.apply(u, Bastet_Dict.Apply.apply(v, w));
  const applyAssoc = dictEqual(lhsApply, rhsApply);

  if (altAssoc && altDist && plusId && applyAssoc) {
    pass("Real code: Alt associativity/distributivity, Plus identity, and Apply associative composition on normal keys");
  } else {
    fail(
      "Real code: Dict Alt/Plus/Apply laws failed",
      JSON.stringify({ altAssoc, altDist, plusId, applyAssoc })
    );
  }
}

// Traversable(Array) branch isolation (ensuring branches do not alias the same mutable Dict)
{
  const T_Arr = Bastet_Dict.Traversable(Bastet_Array.Applicative);
  const T_Opt = Bastet_Dict.Traversable(Bastet_Option.Applicative);
  const branches = T_Arr.traverse((n) => [n, n + 10], { a: 1, b: 2 });
  const expected = [
    { a: 1, b: 2 },
    { a: 1, b: 12 },
    { a: 11, b: 2 },
    { a: 11, b: 12 },
  ];
  const isolated =
    branches.length === 4 &&
    branches.every((d, i) => dictEqual(d, expected[i])) &&
    new Set(branches).size === 4;
  const optOk = dictEqual(T_Opt.traverse((n) => n * 2, { a: 1, b: 2 }), { a: 2, b: 4 });
  const emptyBranches = T_Arr.traverse((n) => [n], {});
  const emptyOk = emptyBranches.length === 1 && dictEqual(emptyBranches[0], {});
  // Non-commutative Writer effect order check:
  const WriterApp = {
    map: (f, [log, x]) => [log, f(x)],
    pure: (x) => ["", x],
    apply: ([logF, f], [logX, x]) => [logF + logX, f(x)],
  };
  const T_Writer = Bastet_Dict.Traversable(WriterApp);
  const [writerLog, writerDict] = T_Writer.traverse((n) => [`${n};`, n * 10], { a: 1, b: 2, c: 3 });
  const writerOk = writerLog === "1;2;3;" && dictEqual(writerDict, { a: 10, b: 20, c: 30 });
  if (isolated && optOk && emptyOk && writerOk) {
    pass("Real code: Traversable(Array/Option/Writer) preserves branch isolation, empty dict, and left-to-right effect order");
  } else {
    fail("Real code: Traversable(Array/Option/Writer) failed", JSON.stringify({ branches, isolated, optOk, emptyOk, writerLog, writerOk }));
  }
}

// ---------------------------------------------------------------------------
// 4. Real-code security / soundness invariants
// ---------------------------------------------------------------------------

// Check 1: __proto__ own key is preserved as an own data property without prototype mutation
{
  const d = JSON.parse('{"__proto__": {"leaked": 1}, "a": 2}');
  const dRight = JSON.parse('{"__proto__": {"leaked": 9}, "b": 3}');
  const inserted = Bastet_Dict.insert("__proto__", { leaked: 1 }, {});
  const mapped = Bastet_Dict.Functor.map((v) => v, d);
  const merged = Bastet_Dict.Alt.alt(d, Bastet_Dict.Plus.empty);
  const mergedOverride = Bastet_Dict.Alt.alt(d, dRight);
  const IdApp = { map: (f, x) => f(x), pure: (x) => x, apply: (f, x) => f(x) };
  const traversed = Bastet_Dict.Traversable(IdApp).traverse((x) => x, d);

  const preservesOwnProto = (obj, expectedLeaked) =>
    Object.prototype.hasOwnProperty.call(obj, "__proto__") &&
    obj["__proto__"]?.leaked === expectedLeaked &&
    obj.leaked === undefined &&
    Object.getPrototypeOf(obj) === Object.prototype;

  const insertOk = preservesOwnProto(inserted, 1);
  const mapOk = preservesOwnProto(mapped, 1) && mapped.a === 2;
  const mergeOk =
    preservesOwnProto(merged, 1) &&
    merged.a === 2 &&
    preservesOwnProto(mergedOverride, 1) &&
    mergedOverride.a === 2 &&
    mergedOverride.b === 3;
  const travOk = preservesOwnProto(traversed, 1) && traversed.a === 2;

  if (insertOk && mapOk && mergeOk && travOk) {
    pass("Real code: __proto__ own key preserved without prototype mutation in insert, map, merge, and traverse");
  } else {
    fail(
      "Real code: __proto__ own key preservation failed",
      JSON.stringify({ insertOk, mapOk, mergeOk, travOk })
    );
  }
}

// Check 2: Plus.empty is frozen against accidental mutation via Bastet_Dict.insert
{
  const isProtected = Object.isFrozen(Bastet_Dict.Plus.empty);
  let insertThrows = false;
  try {
    Bastet_Dict.insert("k", 1, Bastet_Dict.Plus.empty);
  } catch (err) {
    insertThrows = err instanceof TypeError;
  }
  let protoInsertThrows = false;
  try {
    Bastet_Dict.insert("__proto__", { leaked: 1 }, Bastet_Dict.Plus.empty);
  } catch (err) {
    protoInsertThrows = err instanceof TypeError;
  }
  const staysEmpty = Object.keys(Bastet_Dict.Plus.empty).length === 0;
  if (isProtected && insertThrows && protoInsertThrows && staysEmpty) {
    pass("Real code: Plus.empty is frozen against accidental mutation via Bastet_Dict.insert");
  } else {
    fail(
      "Real code: Plus.empty immutability check failed",
      JSON.stringify({ isProtected, insertThrows, protoInsertThrows, staysEmpty })
    );
  }
}

// Check 3: Foldable.Fold_Map_Plus preserves own key order (including __proto__), excludes inherited keys, and keeps left-bias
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
  const FList = Bastet_Dict.Foldable.Fold_Map_Plus(Bastet_List.Plus);
  const FOpt = Bastet_Dict.Foldable.Fold_Map_Plus(Bastet_Option.Plus);
  const FDict = Bastet_Dict.Foldable.Fold_Map_Plus(Bastet_Dict.Plus);

  const src = Object.setPrototypeOf(
    JSON.parse('{"__proto__": 1, "b": 2, "a": 3}'),
    { inherited: 99 }
  );
  const listOut = fromList(FList.fold_map((x) => toList([x, x * 10]), src));
  const optOut = FOpt.fold_map((x) => (x >= 2 ? x : undefined), src);
  const dictOut = FDict.fold_map((x) => ({ shared: x, [`k${x}`]: x * 10 }), src);
  const inheritedOnly = Object.create({ inherited: 99 });
  const emptyListOut = fromList(FList.fold_map((x) => toList([x]), inheritedOnly));

  if (
    JSON.stringify(listOut) === "[1,10,2,20,3,30]" &&
    optOut === 2 &&
    dictOut.shared === 1 &&
    dictOut.k3 === 30 &&
    emptyListOut.length === 0
  ) {
    pass("Real code: Dict.Foldable.Fold_Map_Plus preserves own key order (__proto__), ignores inherited keys, and keeps left-bias");
  } else {
    fail(
      "Real code: Dict.Foldable.Fold_Map_Plus mismatch",
      JSON.stringify({ listOut, optOut, dictOut, emptyListOut })
    );
  }
}

console.log(`\nSummary: ${passed} passed, ${findings} finding(s), ${failed} failure(s)`);
process.exit(failed > 0 || findings > 0 ? 1 : 0);
