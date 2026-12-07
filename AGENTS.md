# AGENTS.md

## Documentation References

**IMPORTANT**: When working with code in this repository, always refer to these official documentation sources:

### ReScript Language Reference
- **ALWAYS USE THIS FOR RESCRIPT CODE**: https://rescript-lang.org/llms/manual/llms.txt
- **LLM Full Documentation**: https://rescript-lang.org/llms/manual/llm-full.txt
- **Language Manual**: https://rescript-lang.org/docs/manual/introduction
- **Use for**:
  - ReScript syntax and language features
  - Standard library APIs
  - Type system details
  - External bindings and interop patterns
  - Best practices and idioms
- Ensure suggestions match this version. Refer to the indexed ReScript manual and LLM documentation.
- When dealing with promises, prefer using `async/await` syntax.
- Never ever use the `Belt` or `Js` modules, these are legacy.
- Always use the `JSON.t` type for json.
- Module with React components do require a signature file (`.resi`) for Vite HMR to work. Only the React components can be exposed from the javascript.

## Development Tools

### ReScript LSP Integration
- **IF the rescript-lsp plugin is installed and available in Claude Code**, use it to structurally analyze, search, and navigate ReScript code
- When available, prefer LSP features for:
  - Document symbols and structure analysis (viewing modules, types, functions)
  - Go to definition and find references
  - Type information and hover documentation
  - Structural navigation within functors and modules
- LSP-based code exploration is more accurate than text-based search for understanding ReScript module structure

## Build & Test Commands
- Clean & build: `yarn clean && yarn build` (or `yarn watch` for dev) — verify 0 compiler warnings
- Test all: `yarn test`
- Single test: `yarn mocha __tests__/Test_Option.res.mjs`
- Formal verification suites (all 13 Z3 + real-code suites): `for f in verification/*/verify.mjs; do node "$f" || exit 1; done`
- Clean: `yarn clean`

## Code Style Guidelines
- **Language**: ReScript v12 with ES modules (`.res.mjs` output)
- **Functional style**: Prefer idiomatic functional ReScript using standard library APIs (e.g., `Dict.fromArray` over `Dict.make()` + `Dict.set`, `Stdlib.Ordering` predicates over raw numeric comparisons, tail-recursive helpers or `reduce`/`reduceRight` over imperative loops)
- **Escape hatches**: Avoid `%raw`, `Obj.magic`, custom `external` JS bindings, and mutable `ref`/`for` loops unless strictly necessary for JS interop contracts (e.g., `Object.defineProperty` for `__proto__`-safe `Dict.insert`) or a proven hot-path constraint; document why pure ReScript cannot express any retained escape hatch
- **Parent-first hierarchy**: Before changing a specialized/child module (`Bastet_Array`, `Bastet_Option`, child functors in `Bastet_Verify`, `Make.*` suites in `Bastet_Test_Core`), check whether the change belongs in the parent functor/module (`Bastet_ArrayF.Make`, `Bastet_Default`, `Bastet_Verify.Compare.<Parent>`, `Bastet_Test_Core.Compare.<X>`) so all subclasses inherit it
- **Delegation over duplication**: Delegate child law functors and test suites via `include` rather than copy-pasting parent definitions; inside parameterized functors (e.g., `Bastet_ArrayF.Make(A)`), consistently use `A.*` operations instead of bypassing `A` with concrete `Array.*` calls
- **Imports**: Use `open` for commonly used modules (e.g., `open Bastet_Interface`)
- **Naming**: snake_case for functions (`fold_left`, `flat_map`), PascalCase for modules/functors
- **Types**: Parametric types use `t<'a>` syntax; module types are SCREAMING_SNAKE_CASE
- **Infix operators**: Define as escaped strings (e.g., `let \"<." = ...`, `let \"|?" = ...`)
- **Pattern matching**: Prefer exhaustive `switch` over if/else
- **Module structure**: Use module types from `Bastet_Interface`, implement as functors when parameterized
- **Error handling**: Use `option` and `Result` types; avoid exceptions
- **Tests**: Use rescript-mocha with bs-jsverify for property-based testing
- **Formatting**: 2-space indentation, modules include type annotations with `with type`

## Upstream Parity & Verification
- **Upstream API parity**: Preserve exported module shapes, functor signatures, and test suite structure from original Bastet; do not add new public helpers or non-upstream test APIs unless explicitly requested
- **Signature checks**: Verify public signatures have not drifted (e.g., `npx rescript-tools doc` and `__tests__/PublicTypeWitnesses.res`) after structural refactors
- **Compiled JS review**: Inspect generated `.res.mjs` output on core module refactors to verify clean exports, inlining, and absence of unintended runtime regressions
- **Formal verification sync**: Whenever editing algebraic modules (`src/Bastet_*.res`), run all 13 `verification/*/verify.mjs` suites and keep `.smt2` models and `verify.mjs` sync checks in lockstep with `src/*.res` and `src/*.res.mjs` (never weaken a formal assertion to make it pass)

## Notes
- Ensure each test has only a single expect statement, using tuples where multiple results need to be tested
- Remember to use conventional commits spec for commit message
- Remember to run `yarn clean && yarn build && yarn test` and all formal verification suites before committing any changes
