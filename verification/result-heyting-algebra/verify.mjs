#!/usr/bin/env node
// Formal verification runner for Bastet_Result.Many_Valued_Logic
// (src/Bastet_Result.res -> src/Bastet_Result.res.mjs).
// Combines:
//   1. Code-to-model sync checks on src/Bastet_Result.res.mjs
//   2. Z3 QF_LIA exhaustive checks on arbitrary chain sub-algebras (n_ok >= 0, n_err >= 0) and nested H8
//   3. Real-code exhaustive replay on H4, nested H8, 3-element chain H6, and 4-element diamond H_diamond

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
    name: "Model sync (Heyting_Algebra.not uses Ok.eq/Error.eq and always flips Ok <-> Error)",
    pattern:
      /let not = a => \{\s*if \(a\.TAG === "Ok"\) \{\s*let a\$p = a\._0;\s*if \(Ok\.eq\(a\$p, Ok\.top\) \|\| !Ok\.eq\(a\$p, Ok\.bottom\)\) \{\s*return \{\s*TAG: "Error",\s*_0: \$\$Error\.bottom\s*\};\s*\} else \{\s*return \{\s*TAG: "Error",\s*_0: \$\$Error\.top\s*\};\s*\}\s*\}\s*let a\$p\$1 = a\._0;\s*if \(\$\$Error\.eq\(a\$p\$1, \$\$Error\.bottom\) \|\| !\$\$Error\.eq\(a\$p\$1, \$\$Error\.top\)\) \{\s*return \{\s*TAG: "Ok",\s*_0: Ok\.top\s*\};\s*\} else \{\s*return \{\s*TAG: "Ok",\s*_0: Ok\.bottom\s*\};\s*\}\s*\};/,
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
  [
    "CHECK_1_LATTICE_STRICT",
    "Z3: Bounded_Distributive_Lattice laws under strict equality (arbitrary n_ok >= 0, n_err >= 0)",
  ],
  [
    "CHECK_2_HEYTING_BOOL_2ELEM",
    "Z3: Heyting_Algebra, Involutive_Heyting_Algebra (strict), & Boolean_Algebra laws for 2-element (Bool) sub-algebras",
  ],
  [
    "CHECK_3_HEYTING_RESIDUATION_UNBOUNDED",
    "Z3: Heyting_Algebra strict pseudocomplement, relative_pseudocomplement, & antitonicity (arbitrary n_ok >= 0, n_err >= 0)",
  ],
  [
    "CHECK_4_EXCLUDED_MIDDLE_INVOLUTION_UNBOUNDED",
    "Z3: Boolean_Algebra.excluded_middle & Involutive_Heyting_Algebra.involution under Quasireflexive_Eq (arbitrary n_ok >= 0, n_err >= 0)",
  ],
  [
    "CHECK_5_NESTED_H8",
    "Z3: Nested H8 = Heyting_Algebra(H4, H4) Heyting, Boolean, Result.Eq(H4, H4) involution, & antitonicity",
  ],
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
// 3. Real-code exhaustive replay on H4, nested H8, 3-element chain H6, and diamond H_diamond
// ---------------------------------------------------------------------------
function checkExhaustiveAlgebra(label, H, elems, { strictInvolution = false, extraInvolutionEq = null } = {}) {
  const VStrict = Bastet_Verify.Heyting_Algebra(H);
  const VQuasi = Bastet_Verify.Compare.Heyting_Algebra(H)(H);
  const BQuasi = Bastet_Verify.Compare.Boolean_Algebra(H)(H);
  const IQuasi = Bastet_Verify.Compare.Involutive_Heyting_Algebra(H)(H);
  const IStrict = Bastet_Verify.Involutive_Heyting_Algebra(H);
  const IExtra = extraInvolutionEq ? Bastet_Verify.Compare.Involutive_Heyting_Algebra(H)(extraInvolutionEq) : null;
  const VLattice = Bastet_Verify.Bounded_Distributive_Lattice(H);
  const VJoin = Bastet_Verify.Join_Semilattice(H);
  const VMeet = Bastet_Verify.Meet_Semilattice(H);
  const VBJoin = Bastet_Verify.Bounded_Join_Semilattice(H);
  const VBMeet = Bastet_Verify.Bounded_Meet_Semilattice(H);
  const VAbsorb = Bastet_Verify.Lattice(H);

  let ok = true;
  let failure = "";

  outer: for (const a of elems) {
    if (
      !VJoin.idempotency(a) ||
      !VMeet.idempotency(a) ||
      !VBJoin.identity(a) ||
      !VBMeet.identity(a) ||
      !VStrict.pseudocomplement(a) ||
      !VQuasi.pseudocomplement(a) ||
      !BQuasi.excluded_middle(a) ||
      !IQuasi.involution(a) ||
      (strictInvolution && !IStrict.involution(a)) ||
      (IExtra && !IExtra.involution(a))
    ) {
      ok = false;
      failure = `unary law failed at a=${JSON.stringify(a)}`;
      break outer;
    }
    for (const b of elems) {
      if (!VJoin.commutativity(a, b) || !VMeet.commutativity(a, b) || !VAbsorb.absorption(a, b)) {
        ok = false;
        failure = `binary law failed at a=${JSON.stringify(a)}, b=${JSON.stringify(b)}`;
        break outer;
      }
      for (const c of elems) {
        if (
          !VJoin.associativity(a, b, c) ||
          !VMeet.associativity(a, b, c) ||
          !VLattice.distributivity(a, b, c) ||
          !VStrict.relative_pseudocomplement(a, b, c)
        ) {
          ok = false;
          failure = `ternary law failed at a=${JSON.stringify(a)}, b=${JSON.stringify(b)}, c=${JSON.stringify(c)}`;
          break outer;
        }
      }
    }
  }

  if (ok) {
    pass(label, `all ${elems.length ** 3} triples passed`);
  } else {
    fail(label, failure);
  }
}

// 3A. H4 = Heyting_Algebra(Bool, Bool)
const H4 = Bastet_Result.Many_Valued_Logic.Heyting_Algebra(Bastet_Bool.Heyting_Algebra)(
  Bastet_Bool.Heyting_Algebra
);
const h4Elems = [
  { TAG: "Error", _0: false },
  { TAG: "Error", _0: true },
  { TAG: "Ok", _0: false },
  { TAG: "Ok", _0: true },
];
checkExhaustiveAlgebra(
  "Real code: H4 = Heyting_Algebra(Bool, Bool) satisfies all lattice, Heyting, strict involution, & Boolean laws",
  H4,
  h4Elems,
  { strictInvolution: true }
);

// 3B. Nested H8 = Heyting_Algebra(H4, H4)
const H8 = Bastet_Result.Many_Valued_Logic.Heyting_Algebra(H4)(H4);
const h8Elems = [
  ...h4Elems.map((x) => ({ TAG: "Error", _0: x })),
  ...h4Elems.map((x) => ({ TAG: "Ok", _0: x })),
];
const H8ResultEq = Bastet_Result.Eq(H4)(H4);
checkExhaustiveAlgebra(
  "Real code: nested H8 = Heyting_Algebra(H4, H4) satisfies all lattice, Heyting, Boolean, & Result.Eq(H4, H4) involution laws",
  H8,
  h8Elems,
  { extraInvolutionEq: H8ResultEq }
);

// 3C. 3-element chain Heyting algebra H6 = Heyting_Algebra(Chain3, Chain3)
const Chain3 = {
  eq: (a, b) => a === b,
  compare: (a, b) => (a < b ? "less_than" : a > b ? "greater_than" : "equal_to"),
  join: (a, b) => (a >= b ? a : b),
  meet: (a, b) => (a <= b ? a : b),
  bottom: 0,
  top: 2,
  not: (a) => (a === 0 ? 2 : 0),
  implies: (a, b) => (a <= b ? 2 : b),
};
const H6 = Bastet_Result.Many_Valued_Logic.Heyting_Algebra(Chain3)(Chain3);
const h6Elems = [0, 1, 2].flatMap((v) => [
  { TAG: "Error", _0: v },
  { TAG: "Ok", _0: v },
]);
checkExhaustiveAlgebra(
  "Real code: H6 = Heyting_Algebra(Chain3, Chain3) satisfies all lattice, Heyting, involution, & Boolean laws",
  H6,
  h6Elems
);

// 3D. 4-element non-chain diamond Boolean algebra (Bool x Bool)
const Diamond4 = {
  eq: (a, b) => a === b,
  compare: (a, b) => (a < b ? "less_than" : a > b ? "greater_than" : "equal_to"),
  join: (a, b) => a | b,
  meet: (a, b) => a & b,
  bottom: 0,
  top: 3,
  not: (a) => ~a & 3,
  implies: (a, b) => (~a & 3) | b,
};
const HDiamond = Bastet_Result.Many_Valued_Logic.Heyting_Algebra(Diamond4)(Diamond4);
const hDiamondElems = [0, 1, 2, 3].flatMap((v) => [
  { TAG: "Error", _0: v },
  { TAG: "Ok", _0: v },
]);
checkExhaustiveAlgebra(
  "Real code: HDiamond = Heyting_Algebra(Diamond4, Diamond4) (non-chain Boolean sub-algebra) satisfies all laws",
  HDiamond,
  hDiamondElems
);

console.log(`\nSummary: ${passed} passed, ${findings} finding(s), ${failed} failure(s)`);
process.exit(failed > 0 || findings > 0 ? 1 : 0);
