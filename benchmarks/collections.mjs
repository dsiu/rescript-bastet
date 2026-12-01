import assert from "node:assert/strict";
import { resolve, join } from "node:path";
import { performance } from "node:perf_hooks";
import { fileURLToPath, pathToFileURL } from "node:url";
import { parseArgs } from "node:util";
import { getHeapStatistics } from "node:v8";
import { fromArray, toArray } from "@rescript/runtime/lib/es6/Stdlib_List.js";

const sampleCount = 7;

async function load(src) {
  const [array, list, dict] = await Promise.all(
    ["Array", "List", "Dict"].map(name =>
      import(pathToFileURL(join(src, `Bastet_${name}.res.mjs`)).href),
    ),
  );
  const intEq = { eq: (a, b) => a === b };
  return { array, list, dict, arrayEq: array.Eq(intEq), listEq: list.Eq(intEq) };
}

function dictWorkload(functionCount, valueCount) {
  const entries = Array.from({ length: valueCount }, (_, i) => [`key${i}`, i]);
  const values = Object.fromEntries(entries);
  const functions = Object.fromEntries(Array.from({ length: functionCount }, (_, i) =>
    [`fn${i}`, value => value + i + 1],
  ));
  return {
    name: "Dict.apply",
    size: `${functionCount} x ${valueCount}`,
    iterations: Math.max(10, Math.floor(100000 / (functionCount * valueCount))),
    run: ({ dict }) => dict.Apply.apply(functions, values),
    expected: entries.map(([key, value]) => [key, value + 1]),
    toArray: Object.entries,
  };
}

function equalityWorkloads(size, iterations) {
  const values = Array.from({ length: size }, (_, i) => i);
  const listValues = fromArray(values);
  const mismatchAt = index => {
    const other = values.slice();
    other[index] = -1;
    return other;
  };
  const comparisons = [
    ["equal", values.slice(), true],
    ["first mismatch", mismatchAt(0), false],
    ["middle mismatch", mismatchAt(Math.floor(size / 2)), false],
    ["last mismatch", mismatchAt(size - 1), false],
    ["unequal lengths", values.slice(0, -1), false],
  ];
  return comparisons.flatMap(([label, other, expected]) => {
    const listOther = fromArray(other);
    return [
      { name: `Array.eq ${label}`, run: ({ arrayEq }) => arrayEq.eq(values, other) },
      { name: `List.eq ${label}`, run: ({ listEq }) => listEq.eq(listValues, listOther) },
    ].map(workload => ({ ...workload, size, iterations, expected }));
  });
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

function measure(run, check, iterations, readMetric) {
  let result;
  const start = readMetric();
  for (let i = 0; i < iterations; i++) result = run();
  const perCall = (readMetric() - start) / iterations;
  check(result);
  return perCall;
}

function summarize(samples, digits) {
  const sorted = samples.toSorted((a, b) => a - b);
  const format = value => value.toFixed(digits);
  return `${format(sorted[Math.floor(sorted.length / 2)])} [${format(sorted[0])}, ${format(sorted.at(-1))}]`;
}

const { values: { allocations }, positionals: [baselinePath, ...extraArgs] } = parseArgs({
  allowPositionals: true,
  options: { allocations: { type: "boolean" } },
});
if (extraArgs.length > 0) {
  throw new Error("Usage: yarn bench [--allocations] [path/to/baseline/src]");
}

if (allocations && typeof getHeapStatistics().total_allocated_bytes !== "number") {
  throw new Error("Allocation benchmarks require a Node version with V8 total_allocated_bytes.");
}
const readMetric = allocations
  ? () => getHeapStatistics().total_allocated_bytes
  : () => performance.now();
const unit = allocations ? "Estimated V8 heap bytes allocated" : "Milliseconds";
const digits = allocations ? 0 : 5;

const current = await load(fileURLToPath(new URL("../src/", import.meta.url)));
const baseline = baselinePath && await load(resolve(baselinePath));
console.log(`Node ${process.version} (${process.platform}/${process.arch})`);
if (baseline) console.log(`Baseline: ${resolve(baselinePath)}`);
console.log(`${unit} per call: median [min, max], ${sampleCount} samples`);
console.log(`workload\tsize\tcalls/sample\tcurrent${baseline ? "\tbaseline" : ""}`);

const cases = [
  ...[[32, 2000], [512, 200], [2048, 50]].flatMap(([size, iterations]) =>
    workloads(size).map(workload => ({ ...workload, size, iterations })),
  ),
  ...[[2, 8], [8, 128], [64, 128], [8, 512], [64, 512]].map(([fns, values]) =>
    dictWorkload(fns, values),
  ),
  ...equalityWorkloads(128, 500),
  ...equalityWorkloads(2048, 100),
  ...equalityWorkloads(32768, 20),
];

for (const workload of cases) {
  const { size, iterations } = workload;
  const prepare = (label, modules) => {
    const run = () => workload.run(modules);
    const check = result => assert.deepStrictEqual(
      workload.toArray ? workload.toArray(result) : result,
      workload.expected,
      `${label} ${workload.name}, size ${size}`,
    );
    check(run());
    measure(run, check, iterations, readMetric);
    return () => measure(run, check, iterations, readMetric);
  };

  const runCurrent = prepare("current", current);
  const runBaseline = baseline && prepare("baseline", baseline);
  const currentSamples = [];
  const baselineSamples = [];
  for (let i = 0; i < sampleCount; i++) {
    if (runBaseline) baselineSamples.push(runBaseline());
    currentSamples.push(runCurrent());
  }

  const row = [workload.name, size, iterations, summarize(currentSamples, digits)];
  if (runBaseline) row.push(summarize(baselineSamples, digits));
  console.log(row.join("\t"));
}
