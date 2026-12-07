#!/usr/bin/env node
// Formal verification runner for Bastet_Functions (src/Bastet_Functions.res -> src/Bastet_Functions.res.mjs):
//   - Monoid.power: Z3 strong-induction & termination proof over all 2^32 signed ints + real-code checks
//   - Traversable.Scan (scan_left, scan_right) & Foldable (intercalate, surround_map): real-code oracle checks

import { execFileSync } from "node:child_process";
import { readFileSync } from "node:fs";
import { dirname, resolve } from "node:path";
import { fileURLToPath } from "node:url";

import * as Bastet_Functions from "../../src/Bastet_Functions.res.mjs";
import * as Bastet_Array from "../../src/Bastet_Array.res.mjs";
import * as Bastet_Dict from "../../src/Bastet_Dict.res.mjs";
import * as Bastet_List from "../../src/Bastet_List.res.mjs";
import * as Bastet_String from "../../src/Bastet_String.res.mjs";
import * as Bastet_Int from "../../src/Bastet_Int.res.mjs";

const __dirname = dirname(fileURLToPath(import.meta.url));
const repoRoot = resolve(__dirname, "../..");
const compiledPath = resolve(repoRoot, "src/Bastet_Functions.res.mjs");
const smtPath = resolve(__dirname, "monoid_power.smt2");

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
// 1. Code-to-model sync checks on src/Bastet_Functions.res.mjs
// ---------------------------------------------------------------------------
const compiledSrc = readFileSync(compiledPath, "utf8");

const syncChecks = [
  {
    name: "Model sync (Monoid.power handles p <= 0, p === 1, even p % 2 === 0, and odd p)",
    pattern:
      /if \(p <= 0\) \{\s*return M\.empty;\s*\}\s*if \(p === 1\) \{\s*return x;\s*\}\s*if \(p % 2 === 0\) \{\s*let x\$p = go\(p \/ 2 \| 0\);\s*return I\.\$less\$colon\$great\(x\$p, x\$p\);\s*\}\s*let x\$p\$1 = go\(p \/ 2 \| 0\);\s*return I\.\$less\$colon\$great\(I\.\$less\$colon\$great\(x\$p\$1, x\$p\$1\), x\);/,
  },
  {
    name: "Model sync (Traversable.Scan.scan_left threads state via map_accum_left)",
    pattern: /let scan_left = \(f, init, xs\) => map_accum_left\(\(b, a\) => \{\s*let b\$p = f\(b, a\);\s*return \{\s*accum:\s*b\$p,\s*value:\s*b\$p\s*\};\s*\}, init, xs\)\.value;/,
  },
  {
    name: "Model sync (Traversable.Scan.scan_right threads state via map_accum_right)",
    pattern: /let scan_right = \(f, init, xs\) => map_accum_right\(\(b, a\) => \{\s*let b\$p = f\(a, b\);\s*return \{\s*accum:\s*b\$p,\s*value:\s*b\$p\s*\};\s*\}, init, xs\)\.value;/,
  },
  {
    name: "Model sync (Foldable.Monoid.intercalate_map fuses f(x) into left fold with {init, acc})",
    pattern:
      /let intercalate_map = \(separator, f, xs\) => \{\s*let go = \(acc, x\) => \{\s*if \(acc\.init\) \{\s*return \{\s*init: false,\s*acc: f\(x\)\s*\};\s*\} else \{\s*return \{\s*init: false,\s*acc: I\.\$less\$colon\$great\(I\.\$less\$colon\$great\(acc\.acc, separator\), f\(x\)\)\s*\};\s*\}\s*\};\s*return F\.fold_left\(go, \{\s*init: true,\s*acc: M\.empty\s*\}, xs\)\.acc;\s*\};/,
  },
];

for (const check of syncChecks) {
  if (check.pattern.test(compiledSrc)) {
    pass(check.name);
  } else {
    fail(
      check.name,
      "src/Bastet_Functions.res.mjs no longer matches the verified model; update monoid_power.smt2 and verify.mjs"
    );
  }
}

// ---------------------------------------------------------------------------
// 2. Z3 strong-induction & termination proofs for Monoid.power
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
  ["CHECK_1_TERMINATION_DESCENT", "Z3: Monoid.power strict descent 1 <= (p/2|0) < p for all 32-bit p >= 2"],
  ["CHECK_2_BASE_CASES", "Z3: Monoid.power base cases (p <= 0 => empty, p == 1 => x) for all p <= 1"],
  ["CHECK_3_INDUCTIVE_EVEN", "Z3: Monoid.power inductive step (even p >= 2) over any lawful MONOID"],
  ["CHECK_4_INDUCTIVE_ODD", "Z3: Monoid.power inductive step (odd p >= 2) over any lawful MONOID"],
  ["CHECK_5_INTERCALATE_MAP_FUSION", "Z3: Foldable.Monoid.intercalate_map fusion law over arbitrary MONOID"],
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
// 3. Real-code differential checks on Bastet_Functions.res.mjs
// ---------------------------------------------------------------------------

// 3A. Monoid.power on String.Monoid & Int.Additive.Monoid
{
  const StrMonoid = Bastet_Functions.Monoid(Bastet_String.Monoid);
  const IntMonoid = Bastet_Functions.Monoid(Bastet_Int.Additive.Monoid);

  let ok = true;
  const exponents = [-2147483648, -100, -1, 0, ...Array.from({ length: 65 }, (_, i) => i), 1000];
  for (const p of exponents) {
    const expectedStr = p <= 0 ? "" : "ab".repeat(p);
    const actualStr = StrMonoid.power("ab", p);
    if (actualStr !== expectedStr) {
      ok = false;
      fail("Real code: Monoid.power (String)", `p=${p}: got length ${actualStr.length}, expected ${expectedStr.length}`);
      break;
    }
    const expectedInt = p <= 0 ? 0 : 3 * p;
    if (IntMonoid.power(3, p) !== expectedInt) {
      ok = false;
      fail("Real code: Monoid.power (Int.Additive)", `p=${p}`);
      break;
    }
  }
  // Exponent addition law: power(x, a + b) == power(x, a) <:> power(x, b)
  for (let a = 0; a <= 16 && ok; a++) {
    for (let b = 0; b <= 16; b++) {
      if (StrMonoid.power("xy", a + b) !== StrMonoid.power("xy", a) + StrMonoid.power("xy", b)) {
        ok = false;
        fail("Real code: Monoid.power exponent addition", `a=${a}, b=${b}`);
        break;
      }
    }
  }
  if (ok) {
    pass("Real code: Monoid.power matches linear repetition & exponent-addition law across [-2^31, 1000]");
  }
}

// 3B. Traversable.Scan (scan_left, scan_right) on Array and List with non-commutative step
{
  const ArrScan = Bastet_Functions.Traversable(Bastet_Array.Traversable).Scan({});
  const ListScan = Bastet_Functions.Traversable(Bastet_List.Traversable).Scan({});

  function listFromArray(arr) {
    let l = 0;
    for (let i = arr.length - 1; i >= 0; i--) l = { hd: arr[i], tl: l };
    return l;
  }
  function listToArray(l) {
    const out = [];
    let cur = l;
    while (cur !== 0) {
      out.push(cur.hd);
      cur = cur.tl;
    }
    return out;
  }

  let ok = true;
  for (let n = 0; n <= 8; n++) {
    const xs = Array.from({ length: n }, (_, i) => `x${i}`);

    // Naive scan_left spec
    const expectedLeft = [];
    let accL = "init";
    for (const x of xs) {
      accL = `(${accL},${x})`;
      expectedLeft.push(accL);
    }
    const actualArrL = ArrScan.scan_left((acc, x) => `(${acc},${x})`, "init", xs);
    const actualListL = listToArray(ListScan.scan_left((acc, x) => `(${acc},${x})`, "init", listFromArray(xs)));

    // Naive scan_right spec
    const expectedRight = new Array(n);
    let accR = "init";
    for (let i = n - 1; i >= 0; i--) {
      accR = `(${xs[i]},${accR})`;
      expectedRight[i] = accR;
    }
    const actualArrR = ArrScan.scan_right((x, acc) => `(${x},${acc})`, "init", xs);
    const actualListR = listToArray(ListScan.scan_right((x, acc) => `(${x},${acc})`, "init", listFromArray(xs)));

    if (
      JSON.stringify(actualArrL) !== JSON.stringify(expectedLeft) ||
      JSON.stringify(actualListL) !== JSON.stringify(expectedLeft) ||
      JSON.stringify(actualArrR) !== JSON.stringify(expectedRight) ||
      JSON.stringify(actualListR) !== JSON.stringify(expectedRight)
    ) {
      ok = false;
      fail(`Real code: Traversable.Scan at n=${n}`, JSON.stringify({ actualArrL, expectedLeft, actualArrR, expectedRight }));
      break;
    }
  }
  if (ok) {
    pass("Real code: Traversable.Scan.scan_left & scan_right match non-commutative prefix/suffix specs on Array & List (n = 0..8)");
  }
}

// 3C. Foldable.Monoid.intercalate, intercalate_map, and Foldable.Semigroup.surround_map
{
  const ArrF = Bastet_Functions.Foldable(Bastet_Array.Foldable);
  const ArrM = ArrF.Monoid(Bastet_String.Monoid);
  const ArrS = ArrF.Semigroup(Bastet_String.Semigroup);
  const ListM = Bastet_Functions.Foldable(Bastet_List.Foldable).Monoid(Bastet_String.Monoid);
  const DictM = Bastet_Functions.Foldable(Bastet_Dict.Foldable).Monoid(Bastet_String.Monoid);

  function listFromArray(arr) {
    let l = 0;
    for (let i = arr.length - 1; i >= 0; i--) l = { hd: arr[i], tl: l };
    return l;
  }

  let ok = true;
  for (let n = 0; n <= 6; n++) {
    const xs = Array.from({ length: n }, (_, i) => `e${i}`);
    const ls = listFromArray(xs);
    const ds = Object.fromEntries(xs.map((v, i) => [`k${i}`, v]));
    const fmt = (s) => `<${s}>`;
    const expectedMapped = xs.map(fmt).join(",");
    if (ArrM.intercalate(",", xs) !== xs.join(",")) ok = false;
    if (ArrM.intercalate_map(",", fmt, xs) !== expectedMapped) ok = false;
    if (ListM.intercalate_map(",", fmt, ls) !== expectedMapped) ok = false;
    if (DictM.intercalate_map(",", fmt, ds) !== expectedMapped) ok = false;
    const expectedSurround = n === 0 ? "|" : `|${xs.map((s) => `[${s}]`).join("|")}|`;
    if (ArrS.surround_map("|", (s) => `[${s}]`, xs) !== expectedSurround) ok = false;
  }
  const sparse = [, 1, , 2, ,];
  if (ArrM.intercalate_map(", ", Bastet_Int.Show.show, sparse) !== "1, 2") ok = false;
  if (ok) {
    pass("Real code: Foldable.Monoid.intercalate, intercalate_map (Array/List/Dict/sparse), & surround_map match exact specs");
  } else {
    fail("Real code: Foldable.Monoid.intercalate / intercalate_map / surround_map mismatch");
  }
}

console.log(`\nSummary: ${passed} passed, ${findings} finding(s), ${failed} failure(s)`);
process.exit(failed > 0 || findings > 0 ? 1 : 0);
