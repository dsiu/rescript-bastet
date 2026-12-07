#!/usr/bin/env node
// Formal verification runner for Bastet_Default, Bastet_Dual, Bastet_Endo, and Bastet_Function.
// Combines:
//   1. Code-to-model sync checks on compiled .res.mjs files
//   2. Z3 checks on Dual.Monoid, Endo/Category, fold_left_default, fold_right_default, and fold_map_default_left/right
//   3. Real-code replay using non-commutative String operations and Bastet_List/Bastet_Option

import { execFileSync } from "node:child_process";
import { readFileSync } from "node:fs";
import { dirname, resolve } from "node:path";
import { fileURLToPath } from "node:url";

import * as Bastet_Default from "../../src/Bastet_Default.res.mjs";
import * as Bastet_Dual from "../../src/Bastet_Dual.res.mjs";
import * as Bastet_Endo from "../../src/Bastet_Endo.res.mjs";
import * as Bastet_Function from "../../src/Bastet_Function.res.mjs";
import * as Bastet_List from "../../src/Bastet_List.res.mjs";
import * as Bastet_Option from "../../src/Bastet_Option.res.mjs";
import * as Bastet_String from "../../src/Bastet_String.res.mjs";

const __dirname = dirname(fileURLToPath(import.meta.url));
const repoRoot = resolve(__dirname, "../..");
const smtPath = resolve(__dirname, "default_dual_endo.smt2");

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

// ---------------------------------------------------------------------------
// 1. Code-to-model sync checks on compiled JS
// ---------------------------------------------------------------------------
const defaultSrc = readFileSync(resolve(repoRoot, "src/Bastet_Default.res.mjs"), "utf8");
const dualSrc = readFileSync(resolve(repoRoot, "src/Bastet_Dual.res.mjs"), "utf8");
const endoSrc = readFileSync(resolve(repoRoot, "src/Bastet_Endo.res.mjs"), "utf8");
const fnSrc = readFileSync(resolve(repoRoot, "src/Bastet_Function.res.mjs"), "utf8");

const syncChecks = [
  {
    src: dualSrc,
    name: "Model sync (Dual.Monoid reverses M.append(b._0, a._0))",
    pattern: /function Monoid\(M\) \{\s*let append = \(a, b\) => \(\{\s*TAG: "Dual",\s*_0: M\.append\(b\._0, a\._0\)/,
  },
  {
    src: endoSrc,
    name: "Model sync (Endo.Monoid composes with <.< and uses Category.id as empty)",
    pattern: /function append\(f, g\) \{\s*return \{\s*TAG: "Endo",\s*_0: \$less\$dot\(f\._0, g\._0\)\s*\};\s*\}[\s\S]*?let empty = \{\s*TAG: "Endo",\s*_0: id\s*\};/,
  },
  {
    src: defaultSrc,
    name: "Model sync (Default.Fold uses Dual(Endo) + flip for fold_left_default and Endo for fold_right_default)",
    pattern:
      /let Dual_Endo = Bastet_Dual\.Monoid_Any\(Bastet_Endo\.Monoid\);[\s\S]*?Bastet_Function\.flip\(f, y, __x\)[\s\S]*?let fold_right_default = \(f, init, xs\) => \{[\s\S]*?Endo_Fold_Map\.fold_map/,
  },
  {
    src: fnSrc,
    name: "Model sync (Function.Profunctor.dimap composes a_to_b >. b_to_c >. c_to_d)",
    pattern: /function dimap\(a_to_b, c_to_d, b_to_c\) \{\s*return \$great\$dot\(\$great\$dot\(a_to_b, b_to_c\), c_to_d\);\s*\}/,
  },
];

for (const check of syncChecks) {
  if (check.pattern.test(check.src)) {
    pass(check.name);
  } else {
    fail(
      check.name,
      "Compiled JS no longer matches the SMT model; update default_dual_endo.smt2 and verify.mjs"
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
  ["CHECK_1_DUAL_MONOID", "Z3: Dual.Monoid associativity, identity, and involution over non-commutative Seq Int"],
  ["CHECK_2_ENDO_CATEGORY", "Z3: Endo.Monoid & Function.Category/Profunctor/Contravariant composition laws"],
  ["CHECK_3_FOLD_LEFT_DEFAULT", "Z3: Default.Fold.fold_left_default === direct fold_left for arbitrary binary step"],
  ["CHECK_4_FOLD_RIGHT_DEFAULT", "Z3: Default.Fold.fold_right_default === direct fold_right for arbitrary binary step"],
  ["CHECK_5_FOLD_MAP_LEFT_RIGHT", "Z3: Default.Fold_Map left === right over non-commutative Monoid"],
  ["CHECK_6_FOLD_MAP_PLUS_LEFT_RIGHT", "Z3: Default.Fold_Map_Plus left === right over List.Plus & Option.Plus"],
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
// Default.Fold on Bastet_List.Foldable with non-commutative string accumulator
{
  const DefaultFold = Bastet_Default.Fold(Bastet_List.Foldable);
  const xs = toList(["a", "b", "c"]);
  const flDirect = Bastet_List.Foldable.fold_left((acc, x) => `(${acc},${x})`, "0", xs);
  const flDefault = DefaultFold.fold_left_default((acc, x) => `(${acc},${x})`, "0", xs);
  const frDirect = Bastet_List.Foldable.fold_right((x, acc) => `(${x},${acc})`, "0", xs);
  const frDefault = DefaultFold.fold_right_default((x, acc) => `(${x},${acc})`, "0", xs);

  const FM = Bastet_Default.Fold_Map(Bastet_String.Monoid)(Bastet_List.Foldable);
  const fmL = FM.fold_map_default_left((s) => `[${s}]`, xs);
  const fmR = FM.fold_map_default_right((s) => `[${s}]`, xs);
  const FMP = Bastet_Default.Fold_Map_Plus(Bastet_List.Plus)(Bastet_List.Foldable);
  const fmpL = FMP.fold_map_default_left((s) => toList([s, s.toUpperCase()]), xs);
  const fmpR = FMP.fold_map_default_right((s) => toList([s, s.toUpperCase()]), xs);

  if (
    flDirect === flDefault &&
    frDirect === frDefault &&
    fmL === "[a][b][c]" &&
    fmL === fmR &&
    JSON.stringify(fmpL) === JSON.stringify(fmpR)
  ) {
    pass("Real code: Default.Fold, Fold_Map, and Fold_Map_Plus match direct folds on non-commutative operations");
  } else {
    fail(
      "Real code: Default.Fold / Fold_Map / Fold_Map_Plus mismatch",
      JSON.stringify({ flDirect, flDefault, frDirect, frDefault, fmL, fmR, fmpL, fmpR })
    );
  }
}

// Dual.Monoid, Endo.Monoid, Function.Profunctor/Contravariant/Bicontravariant, Sequence/Traverse
{
  const DualStr = Bastet_Dual.Monoid(Bastet_String.Monoid);
  const dRes = DualStr.append({ TAG: "Dual", _0: "a" }, { TAG: "Dual", _0: "b" });

  const e1 = { TAG: "Endo", _0: (x) => x * 2 };
  const e2 = { TAG: "Endo", _0: (x) => x + 3 };
  const eComp = Bastet_Endo.Monoid.append(e1, e2); // (x + 3) * 2
  const eIdL = Bastet_Endo.Monoid.append(Bastet_Endo.Monoid.empty, e1);
  const eIdR = Bastet_Endo.Monoid.append(e1, Bastet_Endo.Monoid.empty);

  const dimapped = Bastet_Function.Profunctor.dimap(
    (x) => x + 1,
    (x) => x * 10,
    (x) => x * 2
  ); // ((x + 1) * 2) * 10

  const TravOpt = Bastet_Option.Traversable(Bastet_Option.Applicative);
  const SeqDef = Bastet_Default.Sequence(TravOpt);
  const TravDef = Bastet_Default.Traverse(TravOpt);
  const s1 = SeqDef.sequence_default(5);
  const t1 = TravDef.traverse_default((x) => x + 1, 5);

  if (
    dRes._0 === "ba" &&
    eComp._0(4) === 14 &&
    eIdL._0(4) === 8 &&
    eIdR._0(4) === 8 &&
    dimapped(2) === 60 &&
    s1 === 5 &&
    t1 === 6
  ) {
    pass("Real code: Dual, Endo, Function.Profunctor, and Default.Sequence/Traverse behave lawfully");
  } else {
    fail("Real code: Dual/Endo/Function/Default check failed");
  }
}

console.log(`\nSummary: ${passed} passed, ${findings} finding(s), ${failed} failure(s)`);
process.exit(failed > 0 || findings > 0 ? 1 : 0);
