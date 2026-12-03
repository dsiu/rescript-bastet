import assert from "node:assert/strict";
import { resolve, join } from "node:path";
import { performance } from "node:perf_hooks";
import { fileURLToPath, pathToFileURL } from "node:url";
import { fromArray, toArray } from "@rescript/runtime/lib/es6/Stdlib_List.js";

const sampleCount = 7;

async function load(src) {
  const [array, list, option, { ArrayF, ListF }, dict, functions, int_, string] = await Promise.all(
    ["Array", "List", "Option", "Functors", "Dict", "Functions", "Int", "String"].map(name =>
      import(pathToFileURL(join(src, `Bastet_${name}.res.mjs`)).href),
    ),
  );
  const equality = { eq: (a, b) => a === b };
  const ordering = {
    ...equality,
    compare: (a, b) => (a < b ? "less_than" : a > b ? "greater_than" : "equal_to"),
  };
  const arrayEq = array.Eq(equality);
  const arrayOrd = array.Ord(ordering);
  const listEq = list.Eq(equality);
  const arrayShow = array.Show(int_.Show);
  const listShow = list.Show(int_.Show);
  const arrayIntercalate = functions.Foldable(array.Foldable).Monoid(string.Monoid).intercalate;
  const listIntercalate = functions.Foldable(list.Foldable).Monoid(string.Monoid).intercalate;
  const traverseOption = ArrayF.Option.Traversable.traverse;
  const traverseList = ArrayF.List.Traversable.traverse;
  const genericTraverseOption = array.Traversable(option.Applicative).traverse;
  const genericTraverseList = array.Traversable(list.Applicative).traverse;
  const arrayFoldMapPlusList = ArrayF.List.Fold_Map_Plus.fold_map;
  const listFoldMapPlusList = ListF.List.Fold_Map_Plus.fold_map;
  const dictFoldMapPlusList = dict.Foldable.Fold_Map_Plus(list.Plus).fold_map;
  const listTraverseOption = list.Traversable(option.Applicative).traverse;
  const listTraverseList = list.Traversable(list.Applicative).traverse;
  const dictTraverseOption = dict.Traversable(option.Applicative).traverse;
  const dictTraverseList = dict.Traversable(list.Applicative).traverse;
  return {
    array,
    list,
    arrayEq,
    arrayOrd,
    listEq,
    arrayShow,
    listShow,
    arrayIntercalate,
    listIntercalate,
    traverseOption,
    traverseList,
    genericTraverseOption,
    genericTraverseList,
    arrayFoldMapPlusList,
    listFoldMapPlusList,
    dictFoldMapPlusList,
    listTraverseOption,
    listTraverseList,
    dictTraverseOption,
    dictTraverseList,
    dict,
  };
}

function workloads(size) {
  const input = Array.from({ length: size }, (_, i) => i);
  const listInput = fromArray(input);
  const chunk = x => [x, x + 1, x + 2, x + 3];
  const listChunk = x => fromArray(chunk(x));

  const sparseInput = new Array(size);
  const sparseExpected = new Array(Math.ceil(size / 4) * 8);
  for (let i = 0; i < size; i += 4) {
    sparseInput[i] = i;
    sparseExpected[i * 2] = i;
    sparseExpected[i * 2 + 7] = -i;
  }
  const sparseChunk = x => {
    const result = new Array(8);
    result[0] = x;
    result[7] = -x;
    return result;
  };

  const values = input.slice(0, 8);
  const listValues = fromArray(values);
  const functions = input.map(i => x => i * values.length + x);
  const listFunctions = fromArray(functions);
  const flatExpected = input.flatMap(chunk);
  const applyExpected = Array.from({ length: size * values.length }, (_, i) => i);

  return [
    {
      name: "Array.flat_map dense",
      run: ({ array }) => array.Monad.flat_map(input, chunk),
      expected: flatExpected,
    },
    {
      name: "Array.flat_map sparse",
      run: ({ array }) => array.Monad.flat_map(sparseInput, sparseChunk),
      expected: sparseExpected,
    },
    {
      name: "List.flat_map",
      run: ({ list }) => list.Monad.flat_map(listInput, listChunk),
      expected: flatExpected,
      toArray,
    },
    {
      name: "Array.apply",
      run: ({ array }) => array.Apply.apply(functions, values),
      expected: applyExpected,
    },
    {
      name: "List.apply",
      run: ({ list }) => list.Apply.apply(listFunctions, listValues),
      expected: applyExpected,
      toArray,
    },
  ];
}

function equalityWorkloads(size) {
  const values = Array.from({ length: size }, (_, i) => i);
  const listInput = fromArray(values);
  const cases = [
    ["equal", values.slice(), true, "equal_to"],
    ["first mismatch", values.with(0, -1), false, "greater_than"],
    ["last mismatch", values.with(-1, -1), false, "greater_than"],
    ["unequal lengths", values.slice(0, -1), false, "greater_than"],
  ];

  return cases.flatMap(([name, other, expectedEq, expectedOrd]) => {
    const listOther = fromArray(other);
    return [
      { name: `Array.Eq ${name}`, run: ({ arrayEq }) => arrayEq.eq(values, other), expected: expectedEq },
      { name: `Array.Ord ${name}`, run: ({ arrayOrd }) => arrayOrd.compare(values, other), expected: expectedOrd },
      { name: `List.Eq ${name}`, run: ({ listEq }) => listEq.eq(listInput, listOther), expected: expectedEq },
    ];
  });
}

function dictApplyWorkloads(keyCount) {
  const entries = Array.from({ length: keyCount }, (_, i) => [`key${i}`, i]);
  const values = Object.fromEntries(entries);
  const expected = entries.map(([key, value]) => [key, value + 1]);
  return [1, 8, 32].map(functionCount => {
    const functions = Object.fromEntries(
      Array.from({ length: functionCount }, (_, i) => [`fn${i}`, value => value + i + 1]),
    );
    return {
      name: `Dict.apply (functions=${functionCount})`,
      run: ({ dict }) => dict.Apply.apply(functions, values),
      expected,
      toArray: Object.entries,
    };
  });
}

function arrayTraversalWorkloads(size) {
  const input = Array.from({ length: size }, (_, i) => i);
  const increment = x => x + 1;
  const branchBits = new Map([1, 3, 5, 7].map((n, i) => [Math.floor(size * n / 8), 3 - i]));
  const choices = x => branchBits.has(x) ? fromArray([x + 1, -(x + 1)]) : fromArray([x + 1]);
  const branches = Array.from({ length: 16 }, (_, mask) => input.map(x => {
    const bit = branchBits.get(x);
    return bit !== undefined && (mask & (1 << bit)) !== 0 ? -(x + 1) : x + 1;
  }));
  return [
    {
      name: "Array.traverse Option",
      run: ({ traverseOption }) => traverseOption(increment, input),
      expected: input.map(increment),
    },
    {
      name: "Array.traverse List",
      run: ({ traverseList }) => traverseList(choices, input),
      expected: branches,
      toArray,
    },
    {
      name: "Array.Traversable Option",
      run: ({ genericTraverseOption }) => genericTraverseOption(increment, input),
      expected: input.map(increment),
    },
    {
      name: "Array.Traversable List",
      run: ({ genericTraverseList }) => genericTraverseList(choices, input),
      expected: branches,
      toArray,
    },
  ];
}

function listTraversalWorkloads(size) {
  const input = Array.from({ length: size }, (_, i) => i);
  const listInput = fromArray(input);
  const increment = x => x + 1;
  const branchBits = new Map([1, 3, 5, 7].map((n, i) => [Math.floor(size * n / 8), 3 - i]));
  const choices = x => branchBits.has(x) ? fromArray([x + 1, -(x + 1)]) : fromArray([x + 1]);
  const branches = Array.from({ length: 16 }, (_, mask) => input.map(x => {
    const bit = branchBits.get(x);
    return bit !== undefined && (mask & (1 << bit)) !== 0 ? -(x + 1) : x + 1;
  }));
  return [
    {
      name: "List.Traversable Option",
      run: ({ listTraverseOption }) => listTraverseOption(increment, listInput),
      expected: input.map(increment),
      toArray,
    },
    {
      name: "List.Traversable List",
      run: ({ listTraverseList }) => listTraverseList(choices, listInput),
      expected: branches,
      toArray: result => toArray(result).map(toArray),
    },
  ];
}

function dictTraversalWorkloads(size) {
  const entries = Array.from({ length: size }, (_, i) => [`key${i}`, i]);
  const input = Object.fromEntries(entries);
  const increment = x => x + 1;
  const branchBits = new Map([1, 3, 5, 7].map((n, i) => [Math.floor(size * n / 8), 3 - i]));
  const choices = x => branchBits.has(x) ? fromArray([x + 1, -(x + 1)]) : fromArray([x + 1]);
  const expectedOption = entries.map(([key, value]) => [key, increment(value)]);
  const branches = Array.from({ length: 16 }, (_, mask) => entries.map(([key, value]) => {
    const bit = branchBits.get(value);
    return [key, bit !== undefined && (mask & (1 << bit)) !== 0 ? -(value + 1) : value + 1];
  }));
  return [
    {
      name: "Dict.Traversable Option",
      run: ({ dictTraverseOption }) => dictTraverseOption(increment, input),
      expected: expectedOption,
      toArray: Object.entries,
    },
    {
      name: "Dict.Traversable List",
      run: ({ dictTraverseList }) => dictTraverseList(choices, input),
      expected: branches,
      toArray: result => toArray(result).map(Object.entries),
    },
  ];
}

function unfoldableWorkloads(size) {
  const step = n => (n < size ? [n, n + 1] : undefined);
  const expected = Array.from({ length: size }, (_, i) => i);
  return [
    {
      name: "Array.Unfoldable.unfold",
      run: ({ array }) => array.Unfoldable.unfold(step, 0),
      expected,
    },
    {
      name: "List.Unfoldable.unfold",
      run: ({ list }) => list.Unfoldable.unfold(step, 0),
      expected,
      toArray,
    },
  ];
}

function foldMapPlusWorkloads(size) {
  const input = Array.from({ length: size }, (_, i) => i);
  const listInput = fromArray(input);
  const dictInput = Object.fromEntries(input.map(i => [`key${i}`, i]));
  const listChunk = x => fromArray([x, x + 1, x + 2, x + 3]);
  const expected = input.flatMap(x => [x, x + 1, x + 2, x + 3]);
  return [
    {
      name: "Array.Fold_Map_Plus List",
      run: ({ arrayFoldMapPlusList }) => arrayFoldMapPlusList(listChunk, input),
      expected,
      toArray,
    },
    {
      name: "List.Fold_Map_Plus List",
      run: ({ listFoldMapPlusList }) => listFoldMapPlusList(listChunk, listInput),
      expected,
      toArray,
    },
    {
      name: "Dict.Fold_Map_Plus List",
      run: ({ dictFoldMapPlusList }) => dictFoldMapPlusList(listChunk, dictInput),
      expected,
      toArray,
    },
  ];
}

function showIntercalateWorkloads(size) {
  const input = Array.from({ length: size }, (_, i) => i);
  const listInput = fromArray(input);
  const sparseInput = new Array(size);
  const sparsePresent = [];
  for (let i = 0; i < size; i += 4) {
    sparseInput[i] = i;
    sparsePresent.push(i);
  }
  const strings = input.map(String);
  const listStrings = fromArray(strings);
  const denseShowExpected = `[${strings.join(", ")}]`;
  const sparseShowExpected = `[${sparsePresent.join(", ")}]`;
  const intercalateExpected = strings.join(", ");

  return [
    {
      name: "Array.Show dense",
      run: ({ arrayShow }) => arrayShow.show(input),
      expected: denseShowExpected,
    },
    {
      name: "Array.Show sparse",
      run: ({ arrayShow }) => arrayShow.show(sparseInput),
      expected: sparseShowExpected,
    },
    {
      name: "List.Show",
      run: ({ listShow }) => listShow.show(listInput),
      expected: denseShowExpected,
    },
    {
      name: "Functions.intercalate Array",
      run: ({ arrayIntercalate }) => arrayIntercalate(", ", strings),
      expected: intercalateExpected,
    },
    {
      name: "Functions.intercalate List",
      run: ({ listIntercalate }) => listIntercalate(", ", listStrings),
      expected: intercalateExpected,
    },
  ];
}

function measure(run, check, iterations) {
  let result;
  const start = performance.now();
  for (let i = 0; i < iterations; i++) result = run();
  const msPerCall = (performance.now() - start) / iterations;
  check(result);
  return msPerCall;
}

function summarize(samples) {
  const sorted = samples.toSorted((a, b) => a - b);
  const format = ms => ms.toFixed(5);
  return `${format(sorted[Math.floor(sorted.length / 2)])} [${format(sorted[0])}, ${format(sorted.at(-1))}]`;
}

const [baselinePath, ...extraArgs] = process.argv.slice(2);
if (extraArgs.length > 0) {
  throw new Error("Usage: yarn bench [path/to/baseline/src]");
}

const current = await load(fileURLToPath(new URL("../src/", import.meta.url)));
const baseline = baselinePath && await load(resolve(baselinePath));
console.log(`Node ${process.version} (${process.platform}/${process.arch})`);
if (baseline) console.log(`Baseline: ${resolve(baselinePath)}`);
console.log(`Milliseconds per call: median [min, max], ${sampleCount} samples`);
console.log(`workload\tsize\tcalls/sample\tcurrent${baseline ? "\tbaseline" : ""}`);

for (const [size, iterations, makeWorkloads] of [
  [32, 2000, workloads],
  [512, 200, workloads],
  [2048, 50, workloads],
  [32, 2000, equalityWorkloads],
  [2048, 100, equalityWorkloads],
  [32768, 20, equalityWorkloads],
  [128, 200, arrayTraversalWorkloads],
  [512, 50, arrayTraversalWorkloads],
  [2048, 5, arrayTraversalWorkloads],
  [128, 200, listTraversalWorkloads],
  [512, 50, listTraversalWorkloads],
  [2048, 10, listTraversalWorkloads],
  [32, 400, dictTraversalWorkloads],
  [128, 100, dictTraversalWorkloads],
  [512, 20, dictTraversalWorkloads],
  [32, 500, dictApplyWorkloads],
  [512, 40, dictApplyWorkloads],
  [2048, 10, dictApplyWorkloads],
  [32, 2000, unfoldableWorkloads],
  [512, 100, unfoldableWorkloads],
  [2048, 20, unfoldableWorkloads],
  [32, 1000, foldMapPlusWorkloads],
  [512, 40, foldMapPlusWorkloads],
  [2048, 5, foldMapPlusWorkloads],
  [32, 2000, showIntercalateWorkloads],
  [512, 200, showIntercalateWorkloads],
  [2048, 50, showIntercalateWorkloads],
]) {
  for (const workload of makeWorkloads(size)) {
    const prepare = (label, modules) => {
      const run = () => workload.run(modules);
      const check = result => assert.deepStrictEqual(
        workload.toArray ? workload.toArray(result) : result,
        workload.expected,
        `${label} ${workload.name}, size ${size}`,
      );
      check(run());
      measure(run, check, iterations);
      return () => measure(run, check, iterations);
    };

    const runCurrent = prepare("current", current);
    const runBaseline = baseline && prepare("baseline", baseline);
    const currentSamples = [];
    const baselineSamples = [];
    for (let i = 0; i < sampleCount; i++) {
      if (runBaseline) baselineSamples.push(runBaseline());
      currentSamples.push(runCurrent());
    }

    const row = [workload.name, size, iterations, summarize(currentSamples)];
    if (runBaseline) row.push(summarize(baselineSamples));
    console.log(row.join("\t"));
  }
}
