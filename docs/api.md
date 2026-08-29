# 🔌 API — eslint-clone

> **Today: CLI only, side-effectful. Proposed: programmatic `lint(code)` pure function for Node + browser embed.**

---

## 1. Current Surface (v1.0.0)

### 1.1 CLI

```bash
node src/index.js --file <path>
# Writes: process.cwd()/<basename>.linted.js  (flat, always)
# Sinks:  console.error (per error, chalk) + console.log (summary)
# Exits:  0 always (bug) — should be 1 on lint errors, 2 on crash
```

| Export | Value | Import-safe? | Status |
|--------|-------|--------------|--------|
| `src/index.js` default | none (top-level script) | ❌ executes on `import` | Guard missing (`import.meta.url`) |
| `SyntaxTreeProcessor` | `export default class { process(ast) → Error[] + mutates ast }` | ✅ | God class, mutates by ref |
| `Reporter` | `export default class { static report(opts) }` | ✅ | Static, hard deps (`fs`, `chalk`, `astring`) |

**Hard singletons today:** `fs.readFileSync`, `espree.parse`, `astring.generate`, `chalk`, `console`, `process.cwd()`, `process.exit`. Zero injection → **untestable without child process**.

### 1.2 Types (inferred, no TS)

```ts
type ErrorLocation = string; // `${filePath}:${line}:${column+1}` colon-joined — Windows-buggy
type Diagnostic = { message: string; errorLocation: ErrorLocation; }
type ProcessResult = Diagnostic[]; // + implicit mutated ast

class SyntaxTreeProcessor {
  constructor(filePath: string)
  process(ast: Program): Diagnostic[]
  // hidden: #storeError, #handleLiteral, #handleVariableDeclaration, #handleExpressionStatement, #traverse, #checkDeclarationsNeverChanged
}

class Reporter {
  static report(opts: {errors: Diagnostic[], ast: Program, outputFilePath: string}): void
}
```

### 1.3 Consumption Attempts (today)

```js
// ❌ Can't use as library — triggers I/O + parse + write + process.exit on import
import './src/index.js' // immediately throws ReferenceError if no --file

// ✅ Can instantiate processor directly (if you parse yourself)
import * as espree from "espree"
import SyntaxTreeProcessor from "./src/syntaxTreeProcessor.js"
import * as astring from "astring"

const code = 'var a = "hi"; var b=1; b=2'
const ast = espree.parse(code, {ecmaVersion:2024, loc:true, sourceType:"module"})
const proc = new SyntaxTreeProcessor("virtual.js")
const errors = proc.process(ast)
console.log(errors)            // [] today for var (B02), 1 for quote (but not fixed)
console.log(astring.generate(ast)) // still "var"
```

---

## 2. Proposed Surface (H1–H2)

### 2.1 Pure `lint(code)` — the embed wedge

> *The only wedge vs ESLint/Biome/Oxlint: **browser/edge <50 KB <5 ms** — see `discovery.md` §9.*

```ts
// src/core/lint.js — NEW in H2
export type LintResult = {
  code: string;          // original
  fixed: string;         // astring (or recast) output, idempotent
  errors: LintError[];
  fixedAst: Program;
}

export type LintError = {
  message: string;
  messageId: "singleQuote" | "preferConst" | "preferLet";
  line: number;          // 1-based
  column: number;        // 1-based human
  nodeType: string;
  loc: { start:{line:number,column:number}, end:{line:number,column:number} };
  // future: fix: {range:[number,number], text:string}
}

export function lint(
  code: string,
  opts?: { filePath?: string; fix?: boolean; ecmaVersion?: number }
): LintResult;

// ESM browser entry
// src/browser.js → dist/browser.js (<50 KB gz via vite)
// export { lint } with no fs/chalk deps
```

**Usage:**

```js
// Node
import { lint } from "./src/core/lint.js"
const { errors, fixed } = lint('var a="hi"; var b=1; b=2', {filePath:"a.js"})
// errors: [{message:"use single quotes...", line1,col...}, {message:"use \"const\"...", ...}]
// fixed: "const a='hi';\nlet b=1;\nb=2\n"

// Browser / Worker
import { lint } from "./dist/browser.js"
self.onmessage = (e) => {
  const {errors} = lint(e.data) // sync <5 ms for 1k LOC
  postMessage(errors)
}

// CLI wrapper (refactored index.js)
import { readFile } from "node:fs/promises"
import { lint } from "./src/core/lint.js"
import { formatStylish } from "./src/formatters/stylish.js"

const code = await readFile(filePath, "utf8")
const { errors, fixed } = lint(code, {filePath})
if (opts.fix) await writeFile(outPath, fixed)
console.error(formatStylish(errors))
process.exitCode = errors.length ? 1 : 0
```

### 2.2 Contract & Invariants (H1 gates)

| Invariant | Test |
|-----------|------|
| `lint(fixed).errors.length === 0` (idempotent) | `fast-check` 200 runs — `testing.md` §8 |
| `fixed` always parses: `espree.parse(fixed)` throws none | property test |
| `errors[].line`/`column` 1-based, not 0 | LIT-11 `":1:9"` |
| No fix introduces `SyntaxError` | property + `espree` parse on `fixed` |
| Quote fix preserves escaping: `"it's"` → `'it\'s'` | LIT-05 |
| Member vs reassign heuristic stable | VAR-04..06 |

---

## 3. Formatter Port (proposed)

| Formatter | Input | Output | CLI flag |
|-----------|-------|--------|----------|
| `stylish` (default) | `LintError[]` | `chalk.red Error: ...` | default |
| `json` | `LintError[]` | `JSON.stringify(errors)` | `--format json` |
| `tap` / `junit` | `LintError[]` | TAP/JUnit XML | `--format junit --output-file` |

Current `Reporter.report` hard-coded to `stylish` — split into `formatters/` + `writer` port per Wilson §5.

```ts
export function formatStylish(errors: LintError[], opts: {colors?: boolean}): string
export function formatJson(errors: LintError[]): string
// Reporter becomes: format(errors) + write(file, fixed) — two seams, each injectable
```

See [`ux.md`](./ux.md) for `--no-color` / `NO_COLOR=1` / `chalk.supportsColor` accessibility.

---

## 4. Parser Options (current hard-coded → H1 configurable)

| Option | Today hard-coded | Proposed `lint(code, opts)` |
|--------|------------------|-----------------------------|
| `ecmaVersion` | `2024` | `opts.ecmaVersion ?? "latest"` |
| `sourceType` | `"module"` | `"module"` + `"script"` + `"commonjs"` |
| `loc` | `true` | `true` (always, for reporter) |
| `range` | not passed | `true` (needed for Fixer ranges) |
| `comment` / `tokens` | not passed | `true` (for `astring` `comments` or `recast`) |

Hard-coding is **ADR-001** — simplicity wins for demo, but blocks `range` fixer + comment preservation (B10).

---

## 5. CLI Parities (ESLint contract — see `discovery.md` §5.2)

| Feature | ESLint | Clone today | Clone H1 |
|---------|--------|-------------|----------|
| `lint` + `fix` separation | `--fix` vs verify | always mutates + writes (no flag) | `--fix` opt-in, `--fix-dry-run` |
| Glob | `eslint . --ext .js,.ts` | single `--file` | `--file` × N or glob via `fast-glob` |
| Cache | `--cache` mtime hash | none | optional H3 |
| `--quiet` | only errors | always prints | `process.exitCode` only |
| `--max-warnings 0` | gate | n/a | `warnings` vs `errors` severity |

See [`configuration.md`](./configuration.md) for flat-config proposal and [`getting-started.md`](./getting-started.md) for CLI table.

---

## 6. Migration Snippet — CLI to Programmatic

```diff
- import { parseArgs } from "node:util"
- const filePath = getFilePathFromCLI()
- const code = fs.readFileSync(filePath, "utf8")
- const ast = espree.parse(code, ...)
- const errors = new SyntaxTreeProcessor(filePath).process(ast)
- Reporter.report({errors, ast, outputFilePath})

+ import { lint } from "./src/core/lint.js"
+ const code = await fs.promises.readFile(filePath, "utf8")
+ const { errors, fixed } = lint(code, {filePath, fix: !!opts.fix})
+ await fs.promises.writeFile(outputFilePath, fixed)
+ console.error(formatStylish(errors, {colors: !opts.noColor}))
+ process.exitCode = errors.length ? 1 : 0
```

*The new path is pure: `lint()` has no I/O, no `console`, no `process` — testable per `node:test` without fork.*

---

## 7. Error Handling Contract (proposed, per Carla STRIDE)

| Throw source | Catch in | Display | Exit |
|--------------|----------|---------|------|
| `ENOENT` / `EACCES` `read` | `index.js` main | `chalk.red ENOENT: ...` + `path.relative(cwd)` | `2` |
| `SyntaxError` `espree.parse` | `lint()` → `main` | `Parse error at line:col: ...` | `1` |
| `EACCES` `write` | `main` writer | `Cannot write: ...` no "successfully!" lie | `2` |
| Missing arg | `parseArgs` | usage + `Error: Please provide --file` | `1` (not `ReferenceError`) |

Today: 4 uncaught stacks — see [`analysis/quality-report.md`](./analysis/quality-report.md) §4.

---

*Status: Current surface documented from source; proposed surface is H1–H2 gated — do not implement without `docs/roadmap.md` approval.*
