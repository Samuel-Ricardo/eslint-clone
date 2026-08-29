# eslint-clone — Exhaustive Test Strategy & Gap Analysis

> **QA Engineer:** Carla ✅ · Avanade Method C.O.D.E.  
> **Date:** 2026-08-29 · **Runtime:** Node 25.4.0 · **Scope:** `C:\Users\Desktop\Desktop\Projects\js\vanilla\eslint-clone` — 238 LOC, 3 deps, 0% coverage  
> **Status:** 🔴 REJECT — Test suite missing, 7/7 quote diagnostics report-only, 0/3 var→const/let fixes broken  
> **Inputs:** `src/index.js` (52 LOC), `src/syntaxTreeProcessor.js` (147 LOC), `src/reporter.js` (39 LOC), `target/error.js` (22 LOC fixture), `error.linted.js` (lossy output)

---

## Table of Contents
1. [Executive Summary & Verdict](#1-executive-summary--verdict)
2. [Test Strategy for a Linter (Pyramid)](#2-test-strategy-for-a-linter-pyramid)
3. [Coverage Gap Analysis — Branch by Branch](#3-coverage-gap-analysis--branch-by-branch)
4. [Boundary Value Analysis (BVA) — Linter-Specific](#4-boundary-value-analysis-bva--linter-specific)
5. [Adversarial Test Vectors (Summary)](#5-adversarial-test-vectors-summary)
6. [Master Test Plan — Cases with ID, Preconditions, Steps, Expected](#6-master-test-plan--cases-with-id-preconditions-steps-expected)
7. [Reference Implementation — Node Native & Vitest Snippets](#7-reference-implementation--node-native--vitest-snippets)
8. [Property-Based & Mutation Testing](#8-property-based--mutation-testing)
9. [Test Data & Fixtures Strategy](#9-test-data--fixtures-strategy)
10. [CI, Coverage & Quality Gates](#10-ci-coverage--quality-gates)
11. [Appendices](#11-appendices)

---

## 1. Executive Summary & Verdict

| Metric | Actual | Expected | Gap |
|--------|--------|----------|-----|
| **Unit tests** | 0 | ≥40 | -40 |
| **Integration tests** | 0 | ≥10 | -10 |
| **E2E CLI tests** | 0 | ≥8 | -8 |
| **Coverage (lines/branches)** | 0% / 0% | ≥80% branches | -80% |
| **Mutation score** | n/a | ≥70% killed | - |
| **Fixture `target/error.js` → `error.linted.js`** | 7 errors, 0 fixes, comments stripped | 10 errors (7 quotes + 3 var), 10 fixes, comments preserved | 3 missing diagnostics + 10 missing fixes + 4 comment lines lost |
| **`npm test`** | `echo "Error: no test specified" && exit 1` | `vitest run --coverage` or `node --test` | placeholder |
| **CI** | none | GitHub Actions 18/20/22/25 matrix | absent |

**Verdict:** **REJECT**. This is an *adversarial QA block* — no test can pass because harness does not exist, and manual repro proves core `var→const/let` rule dead (hook casing bug `variableDeclaration` vs `VariableDeclaration`), quote rule report-only (astring re-emits `"`), and lossy codegen. Any release would be false-positive “fixed”.

**What “done” looks like:** see §10 gates. Minimum to unblock: fix P0 B01–B03, add guard + error handling, ship §7 harness with ≥40 passing tests, CI green, coverage ≥80% branches.

---

## 2. Test Strategy for a Linter (Pyramid)

A linter is **pure function** at its core: `lint(source:string) → {diagnostics:[], fixedSource:string, ast }` plus **side-effect shell**: `CLI → fs → parse → lint → format → write`. Test accordingly.

### 2.1 Pyramid (Linter-Adjusted)

```
              /\
             /E2E\        5–10% — CLI black-box, real fs, snapshots, exit codes
            /------\
           /  INT  \      15–25% — parse→process→report pipeline, astring, chalk mocked
          /--------\
         /  UNIT   \     65–75% — Rule isolation (RuleTester pattern)
        /----------\
```

**Why linter-specific:** Rules are combinatorial (AST node types × positions). Most bugs hide in **traversal edge-cases** and **fix vs report divergence** (this clone's hallmark). Real ESLint achieves confidence via `RuleTester` — a mini harness that asserts `invalid: {code, errors, output}`. Clone must replicate that pattern rather than testing the collapsed `SyntaxTreeProcessor` god class as one unit.

### 2.2 Phase Map (Shift-Left)

| Phase | Scope | Harness | Example |
|-------|-------|---------|---------|
| **Static** | types, lint of the linter itself | `tsc --noEmit`, `eslint` on clone repo | catch missing `chalk` import before runtime |
| **Unit — Literal rule** | `#handleLiteral` isolated | Vitest or `node:test` with synthetic AST node | `Literal raw='"hi"'` → 1 error + `raw` mutated to `'hi'` |
| **Unit — Var rule** | `#handleVariableDeclaration` + `#handleExpressionStatement` + `#checkDeclarationsThatNeverChanged` | RuleTester mini-harness feeding real `espree.parse` snippets | `var a=1;` → `const a=1;` ; `var b={}; b.x=1;` → `const` ; `var c=1; c=2;` → `let` |
| **Unit — Traversal** | `#traverse` visitor dispatch | Mock hooks, spy on `hooks[Type]` calls | `VariableDeclaration` fires, `variableDeclaration` does not |
| **Unit — Reporter** | sort, chalk formatting, `astring` generation | Mock `fs.writeFileSync`, `console.error` | sort `"10:1"` vs `"2:1"` numeric; Windows `C:\` path not NaN |
| **Integration** | `index.js` orchestration (with deps injected) | `fs` stub + `espree` real | `read → parse → process → report → write` pipeline produces `.linted.js` |
| **E2E CLI** | `node src/index.js --file <path>` child process | `node:child_process spawnSync`, temp dirs | `--file target/error.js` exit 1 with 7 errors, `error.linted.js` snapshot |
| **Property** | invariants over random JS | `fast-check` | `fixed = lint(lint(source))` idempotent; no fix introduces SyntaxError |
| **Mutation** | kill mutants via existing tests | `stryker-js` | mutant `includes('"')`→`includes("'")` must be killed |
| **Performance / Soak** | 100k lines, deep nesting | `vitest bench` | traverse does not stack-overflow, <500 ms per 10k LOC |
| **Security / Fuzz** | parser fuzz, path traversal fuzz | `fast-check`, `zx` fuzz | `espree.parse( randomBytes )` never throws uncaught |

### 2.3 Tooling Recommendation

| Need | Recommended | Alternate | Rationale |
|------|-------------|-----------|-----------|
| Unit/integration | **Vitest** (`vitest@2`, `jsdom` not needed) + `c8`/`v8` coverage | `node:test` (`node --test` + `node:assert/strict`), `uvu` | Vitest gives `RuleTester`-style `describe/it`, snapshot, mock, coverage, watch. Node native avoids deps. Both shown in §7 |
| E2E child process | `node:child_process` + `tmp` (`node:fs/mkdtempSync`) | `execa` | zero dep |
| Property | `fast-check@3` | `jsverify` | generates random JS snippets, AST-aware |
| Mutation | `@stryker-mutator/core` | `pitest` port | proves test quality beyond coverage |
| Fixture diff | `vitest` snapshot + `prettier` normalization or `diff` | `jest` | snapshot `target/error.js → expected.linted.js` |

**Script contract** (replace placeholder):

```json
{
  "scripts": {
    "test": "vitest run --coverage --reporter=verbose",
    "test:watch": "vitest",
    "test:node": "node --test --test-coverage test/**/*.test.js",
    "test:mutation": "stryker run",
    "coverage:check": "c8 check-coverage --lines 80 --branches 80 --functions 80"
  }
}
```

### 2.4 Testability Refactors Required Before High ROI

Testing the current code *as-is* is possible but painful due to **hard privates + top-level side effects + global singletons**. Minimal seams to add (P0, <1 day):

```js
// src/index.js — extract main() and inject deps
export function getFilePathFromCLI(argv = process.argv) { /* use argv, no chalk global */ }
export async function main({ fs = nodeFs, espree, reporter = Reporter, argv, cwd = process.cwd() } = {}) {
  const filePath = getFilePathFromCLI(argv);
  const code = await fs.promises.readFile(path.resolve(cwd, filePath), "utf8"); // try/catch
  let ast; try { ast = espree.parse(code, {ecmaVersion:2024, loc:true, range:true, comment:true, tokens:true, sourceType:"module"}); } catch(e){ reporter.printParseError(e); process.exitCode=1; return; }
  const processor = new SyntaxTreeProcessor(filePath);
  const diagnostics = processor.process(ast);
  const fixed = astring.generate(ast, { comments:true }); // or recast
  await fs.promises.writeFile(outputPath, fixed, "utf8");
  reporter.report({errors: diagnostics, outputPath});
  process.exitCode = diagnostics.length ? 1 : 0;
}
if (import.meta.url === `file://${process.argv[1]}`) main();

// src/syntaxTreeProcessor.js — expose seam without breaking encapsulation
export class SyntaxTreeProcessor {
  // keep #private but add: 
  getVariablesForTest(){ return [...this.#variables.entries()]; }
  getErrorsForTest(){ return [...this.#errors]; } // after switching #errors to Array (recommended)
}
// or use symbol: export const _private = Symbol.for("test:private"); this[_private] = {errors:[]};

// src/reporter.js — inject console/chalk/fs/astring
static report({errors, ast, outputFilePath, console = global.console, chalk = defaultChalk, fs = nodeFs, generate = astring.generate} = {}) {}
```

Without these, tests must `child_process.fork` for every unit case — slow, flaky.

---

## 3. Coverage Gap Analysis — Branch by Branch

> **Current: 0%** — No file executed by harness. Below enumerates **every branch/edge** that *should* be covered but isn't, with **uncovered condition** and **test to add**.

### 3.1 `src/index.js` — 52 LOC

| Line(s) | Branch / Statement | Type | Uncovered Condition | Test ID to Add |
|---------|-------------------|------|---------------------|----------------|
| 8–30 | `getFilePathFromCLI` try/catch | **error path** | `parseArgs` throws (unknown option, missing value) → catch should print `chalk.red(...)` — **masked by missing import** | E2E-01, UNIT-CLI-01 |
| 14–16 | `alias:"f"` vs `short:"f"` | **branch** | `-f` short flag — currently ignored → unknown option error | E2E-02 |
| 20 | `if (!file) throw` | **true/false** | no `--file` supplied | E2E-01 |
| 24 | `chalk.red` without import | **ReferenceError** | error path itself crashes | UNIT-CLI-02 |
| 32 | top-level execution on import | **side effect** | `import "./index.js"` should NOT execute CLI | UNIT-CLI-03 |
| 33–36 | `path.basename(filePath,".js")` | **branches** | `filePath` with `.js`, `.jsx`, `.ts`, no ext, absolute `C:\...`, relative `a/b.js`, traversal `../../etc/passwd` | UNIT-PATH-01..06 |
| 38 | `fs.readFileSync` | **throws** | `ENOENT`, `EACCES`, `EISDIR`, empty file | INT-01..04 |
| 39–43 | `espree.parse` | **throws** | SyntaxError (missing `)`, invalid import, very large file) | INT-05, FUZZ-01 |
| 43 | `sourceType:"module"` vs `"script"` | **semantic** | CJS `require` file parsed as module | UNIT-PARSE-01 |
| 45–51 | `Reporter.report` orchestration | **integration** | pipeline returns 7 vs 10 diagnostics | INT-06 |

**Branch coverage if harness added:** 100% lines, but **interop of error paths currently 0%**.

### 3.2 `src/syntaxTreeProcessor.js` — 147 LOC

#### `#storeError(message, {line,column})`

| Branch | Uncovered | Test |
|--------|-----------|------|
| destructuring `null` loc → throw | `node.loc === undefined` (synthetic node) | UNIT-STORE-01 |
| `column+1` off-by-one | column 0 → 1-based human col | UNIT-STORE-02 |
| `Map.set` overwrite vs Array push | two errors same `file:line:col` (quote+var) — second silently wins | UNIT-STORE-03 |
| Windows `C:\` colon in filePath → reporter `split(":")` mis-parse | `C:\a\b.js:1:1` | UNIT-STORE-04 |
| filePath with `:` in name | `my:file.js:1:1` | UNIT-STORE-05 |

#### `#handleLiteral(node)` — *single-quote rule*

| # | Condition | Uncovered | Mutation to Kill | Test ID |
|---|-----------|-----------|------------------|---------|
| L27 | `node.raw && typeof value === "string"` false | `value:number`, `value:null`, `value` RegExp, `raw` undefined (acorn without raw) | `raw:false` mutant | LIT-01..04 |
| L29 | `raw.includes('"')` true/false | `raw = "'hi'"` (single) → no error; `raw='"hi"'` → error; `raw="'\"mixed\"'"` → true | `includes('"')→includes("'")` mutant | LIT-05..07 |
| L30 | `loc.start` exists | `Literal` with no `loc` | — | LIT-08 |
| — | **Fix not applied** (B03) | `node.raw` never mutated; `astring` re-emits `"` | fix `raw="'hi'"` mutant survives (no test kills it) | LIT-FIX-01 |
| — | **TemplateLiteral not flagged** | `` `hi` ``, `` `hi ${x}` `` | — | LIT-09 |
| — | **Directive literal** `"use strict"` at Program top | should it be single-quote? ESLint exempts directive prologues — clone flags it (false positive) | — | LIT-10 |
| — | **Escaped single inside double** `"it's"` → `'it\'s'` escaping | correct escaping required | — | LIT-11 |
| — | **Unicode / emoji** `"Hello 🌍"` | surrogate pair length, raw slicing | — | LIT-12 |
| — | **Empty string** `""` vs `''` | both empty but quote style | — | LIT-13 |

**Current behavior probed:** 7 double literals in `target/error.js` all report, but 0 fixed. No false-negative test (single quotes should not report) exists.

#### `#handleVariableDeclaration(node)`

| Branch | Uncovered | Test |
|--------|-----------|------|
| `var`, `let`, `const` kind | `var a=1` vs `let b=1` vs `const c=1` | VAR-DECL-01..03 |
| multi declarators `var a=1, b=2` shared ref bug | `var a=1,b=2; b=2;` → `a` incorrectly becomes `let` | VAR-DECL-04 |
| destructuring `var {a}=o`, `var [x]=arr` | `declaration.id.name` undefined → `TypeError` or silent skip | VAR-DECL-05 |
| `for (var i=0;;)` loop var | `VariableDeclaration` inside `ForStatement` — should be handled? | VAR-DECL-06 |
| shadowing `var x` global + `function f(){var x}` | Map collision — last write wins | VAR-DECL-07 |

#### `#handleExpressionStatement(node)` — *prefer const/let*

Cyclomatic 6 → **12 branch combos**:

| # | Predicate | T/F uncovered | Test ID |
|---|-----------|---------------|---------|
| 1 | `!expression.left` (CallExpression `foo()`, Update `x++`) | return early | EXPR-01,02 |
| 2 | `!has(varName)` unknown var | return early (global `console`, `test`) | EXPR-03 |
| 3 | `expression.left.type === "MemberExpression"` && `stage===declaration` | true/false | EXPR-04..05 |
| 4 | `originalKind === "const"` early return | `const x={}; x.y=1` → no error | EXPR-06 |
| 5 | `[kind, originalKind].includes("let")` true → idempotent | `let x=1; x=2; x=3` → only first reports | EXPR-07 |
| 6 | else → `useLet` report + mutate `kind="let"` | `var x={}; x=1` | EXPR-08 |
| 7 | `varName = (left.object || left).name` — chained `a.b.c` | `a.b.c=1` → undefined | EXPR-09 |
| 8 | `varName = ...` — computed `arr[0]=1` | `object.name` | EXPR-10 |
| 9 | reassignment after `MemberExpression` const flip → let | `var o={}; o.x=1; o=2` → const→let | EXPR-11 |
|10| already `let` then `MemberExpression` | `let o={}; o.x=1` → stay let | EXPR-12 |
|11| `UpdateExpression` `x++` not handled — silently ignored (should be `let`?) | `var x=1; x++` | EXPR-13 |
|12| `For...` / `with` — not handled | `var i` in loop mutated? | EXPR-14 |

**All 14 currently uncovered** — bug B02 prevents any reaching because `#variables` empty, so `EXPR` early-return dominates; latent branches untested.

#### `#traverse(node)`

| Branch | Uncovered | Test |
|--------|-----------|------|
| `hooks[node.type]?.()` dispatch | `Literal`, `VariableDeclaration` (broken), `ExpressionStatement` — verify call count | TRAV-01 |
| `for..in` primitive skip `typeof!==object` | `node.type` string skipped | TRAV-02 |
| `for..in` visits `loc` object | extra recursion, not a node | TRAV-03 |
| `null` child `if (!node) return` | `node` null, `array[null]` | TRAV-04 |
| array child `Program.body` array | `for..in` over array indices | TRAV-05 |
| prototype pollution `for..in` includes `__proto__` | crafted AST with `__proto__:{polluted:true}` → `traverse` visits polluted key → could pollute `Object.prototype` if assignment existed (here read-only, but visitor still enumerates) | TRAV-SEC-01 |
| deep nesting stack overflow | `a && b && c ...` 20k depth | TRAV-06 |
| `visitorKeys` vs `for..in` equivalence | explicit keys should be used | TRAV-07 |

#### `#checkDeclarationsThatNeverChanged()`

| Branch | Uncovered | Test |
|--------|-----------|------|
| `stage===declaration` && `kind!=="const"` filter true | `var x=1` never mutated → should become `const` | CHECK-01 |
| `kind==="const"` already → no error | `const y=1` | CHECK-02 |
| `kind==="let"` mutated → but `stage===declaration` false? no error | `var z=1; z=2` → `let` | CHECK-03 |
| multi declarators share ref → double error? | `var a=1,b=2` both `declaration` → both → reports duplicate? | CHECK-04 |
| `Map` empty → forEach none | current bug B02 → loop never runs | CHECK-05 |

### 3.3 `src/reporter.js` — 39 LOC

| Line | Branch | Uncovered | Test |
|------|--------|-----------|------|
| 9–14 | `sort` comparator `split(":").slice(1)` + string `aLine!==bLine` + `aLine - bLine` coercion | `"10"` vs `"2"` sort, Windows `C:\` colon, `":"` in filename, numeric vs lexicographic, stable sort | REP-01..05 |
| 15–19 | `console.error` per error with chalk | verify stderr call count, `chalk.red` prefix, `chalk.gray` location, no call when 0 errors | REP-06 |
| 20 | `astring.generate(ast)` lossy: comments stripped, quotes double, indent 2 | `// comment` preserved?, `"` vs `'` | REP-07 |
| 21 | `fs.writeFileSync` throws `EACCES`, `ENOSPC`, `EROFS` | uncaught crash | REP-08 |
| 22–33 | summary `if (!errors.length) green / else red` + always `Code fixed ...` | false positive “fixed” when 0 fixes (B02+B03) | REP-09 |
| — | exit code never set | `process.exitCode` should be 1 if errors | REP-10 |
| — | injection of `console`, `chalk`, `fs` | hard-coded globals untestable | REP-11 |

### 3.4 Summary: Edge Cases vs Rules Matrix

| Rule \ Edge | Empty file | 1-char file | 100k lines | Unicode/emoji | Template literal | Directive | Destructure | Shadow | MemberExpression | Update `x++` | Computed `a[0]` | Chained `a.b.c` |
|-------------|------------|-------------|------------|---------------|------------------|-----------|-------------|--------|------------------|--------------|-----------------|-----------------|
| **single-quote** | ❌ untested | ❌ | ❌ | ❌ | ❌ | ❌ false pos | n/a | n/a | n/a | n/a | n/a | n/a |
| **prefer-const/let** | n/a | n/a | ❌ stack overflow risk | n/a | n/a | n/a | ❌ crash | ❌ collision | ⚠️ partially but heuristic wrong | ❌ silent ignore | ❌ heuristic brittle | ❌ undefined varName |

Legend: ❌ uncovered / missing, ⚠️ covered but buggy.

---

## 4. Boundary Value Analysis (BVA) — Linter-Specific

Inspired by ISTQB BVA + Avanade `boundary-value-analysis.task.md` — but applied to **parser/linter domains**, not typical CRUD ranges.

### 4.1 Domains & Boundaries

| Domain | Partition | BVA Points (Test Values) | Current Status |
|--------|-----------|--------------------------|----------------|
| **File size (bytes / LOC)** | empty (0), 1 char, 1 line, nominal 22 LOC, 999 LOC, 10k LOC, 100k LOC, 1M LOC | `0,1,2, n/2, b-1,b,b+1` | 0 tested |
| **File path** | empty string, `:` in name, Windows `C:\a\b.js`, Unix `/a/b.js`, relative `a/b.js`, traversal `../../etc/passwd`, 255-char name, `foo.jsx` ext | at min/max length, with/without ext, absolute/relative | 0 tested |
| **Literal raw length** | `""` (2), `"a"` (3), 1k char string, 100k char string | 0,1,2, max-1, max | not tested |
| **Quote style** | `'` single, `"` double, `` ` `` template, mixed `'\"'` | each partition at boundary | only `"` true tested via fixture duplicates |
| **Variable declarators per `VariableDeclaration`** | 1 (`var a=1`), 2 (`var a=1,b=2`), 10, 100 | 0 (empty? synthetic), 1,2, max | only 1 tested |
| **Reassignments per variable** | 0 (never), 1 (`x=1`), 2, 10, 100 | 0,1,2, max | 0, 4 tested |
| **AST depth** | 1 (`var a=1`), 10 nested `if`, 1000 chain `a&&b&&...`, 20000 | 0,1,10, depth-1, depth | not tested (stack overflow risk) |
| **LOC column offset** | col 0, col 1, col 80, col 10k | 0±1, 80±1 | never asserts `column+1` correctness |
| **Errors per location** | 0,1,2 at same `line:col` (quote+var) | 0,1,2 | not tested (Map overwrites) |
| **Comments** | 0,1,4 (fixture), 100 comments | 0,1, max | 0 vs 4 diff observed but not asserted |

### 4.2 Detailed BVA Table — File Size / Large File DoS

| ID | Input | Boundary | Expected | Why Critical |
|----|-------|----------|----------|--------------|
| BVA-FS-01 | empty file `""` | minimum (0 bytes) | 0 errors, `ast` Program empty body, `astring` outputs `""`, exit 0 | empty file is valid JS (no SyntaxError) — currently untested, `espree.parse("")` succeeds |
| BVA-FS-02 | `";"` (1 line, 1 char `;`) | just above min | 0 errors, no crash | minimal non-empty |
| BVA-FS-03 | 100k lines `var a0=0;\n...var a99999=99999;` | just below large | <500 ms, no stack overflow, heap <200 MB | DoS / performance regression detector |
| BVA-FS-04 | 1M lines (or 10 MB file) | just above large | graceful `ENOSPC`/OOM handling or streamed error, not crash | resource exhaustion |
| BVA-FS-05 | deep nesting `let x = ((((...(1)...))))` 10k depth | recursion limit | iterative traversal or error `RangeError: Maximum call stack` caught | stack overflow via `#traverse` recursion |
| BVA-FS-06 | single line 10k columns `var a="a...10000 chars"` | max column | column `10001` reported correctly (`column+1`) | column overflow / truncation |

### 4.3 BVA — Literal Quotes

| ID | Code Snippet | Raw | Expected | Boundary |
|----|--------------|-----|----------|----------|
| BVA-LIT-01 | `""` | `""` 2 chars | error: `singleQuote` (empty double) | at min length |
| BVA-LIT-02 | `''` | `''` | no error | at min single |
| BVA-LIT-03 | `` `` `` | `` ` ` `` | no error | empty template (different node type) |
| BVA-LIT-04 | `"a"` | `"a"` 3 chars | error, fix `'a'` | just above min |
| BVA-LIT-05 | `"'a'"` (single containing double) | `"'a'"` | no error? raw includes `"`? actually `"'a'"` raw includes `"`? no, outer `'`, inner `"` is value, not raw delimiter — but current `includes('"')` checks value substring, false positive | **false positive candidate** |
| BVA-LIT-06 | `'"a"'` (double containing single) | `'"a"'` | error → fix `'"a"'`? escaping | boundary mixed quotes |
| BVA-LIT-07 | `"it's"` | `"it's"` | error → fix `'it\'s'` with escaped `'` | escaping |
| BVA-LIT-08 | `"Hello 🌍"` | `"Hello 🌍"` | error, emoji preserved after fix | unicode |
| BVA-LIT-09 | `"a".repeat(10000)` literal part | `"a...10000"` | error, 10k length preserved | max length |
| BVA-LIT-10 | `"use strict";` directive at Program top | `"use strict"` | ESLint exempts? Clone flags → false positive edge | directive prologue |

### 4.4 BVA — `var/let/const` Inference

| ID | Code | Stage Transition | Expected Kind | Boundary |
|----|------|------------------|---------------|----------|
| BVA-VAR-01 | `var x=1` (never reassigned) | `declaration` → `checkNeverChanged` | `const` | 0 reassignments |
| BVA-VAR-02 | `var x=1; x=2` (1 reassignment) | `declaration` → `expressionDeclaration` (plain) | `let` | 1 reassignment (min for let) |
| BVA-VAR-03 | `var x=1; x=2; x=3` (2+) | `declaration` → `expressionDeclaration` → idempotent | `let` | nominal |
| BVA-VAR-04 | `var o={}; o.x=1` (member only) | `declaration` → `expressionDeclaration` (member) | `const` | 1 member mutation boundary |
| BVA-VAR-05 | `var o={}; o.x=1; o=2` | `declaration` → const → let flip | `let` | mixed member then plain (const→let) |
| BVA-VAR-06 | `var {a,b}=o;` destructuring | `declaration.id.name` undefined → crash or skip | should report or graceful? | destructuring boundary |
| BVA-VAR-07 | `var a=1, b=2; b=3` | shared ref bug → `a` incorrectly mutated? | `a:const, b:let` separately | multi declarator |
| BVA-VAR-08 | `function f(){var x=1} var x=2` shadow | Map collision → last wins | scope-aware: two distinct `x` | shadowing boundary |
| BVA-VAR-09 | `var x=1; x++` UpdateExpression | not handled → silent ignore, should be `let` | `let` | increment boundary |
| BVA-VAR-10 | `for(var i=0;i<10;i++) {}` | loop var mutated each iteration → `let`? | `let` or exempt? | loop boundary |
| BVA-VAR-11 | `var x=1; console.log(x)` (read not write) | no ExpressionStatement mutation → `const` | `const` | read-only usage |

---

## 5. Adversarial Test Vectors (Summary)

Full adversarial breakdown lives in `docs/analysis/quality-report.md` §3–4. Here the **test vectors** to prove each threat is covered by harness.

| Threat | Vector Code / Input | Expected Behavior | Negative Behavior if Unfixed | Test ID |
|--------|---------------------|-------------------|------------------------------|---------|
| **Path traversal CLI** | `node src/index.js --file ../../../../etc/passwd` | resolve to `cwd`-relative, reject outside root with `EACCES` message, exit 2 | reads arbitrary FS | SEC-01 |
| **Windows colon sort** | `C:\Users\me\proj\target\error.js:10:1` vs `:2:1` | sort numeric `2` before `10`, no `NaN` | `split(":")` yields `["C","\\Users...","10","1"]` → NaN compare | SEC-02 |
| **Prototype pollution via `for..in`** | `JSON.parse('{"type":"Literal","value":"hi","__proto__":{"polluted":true}}')` fed to `traverse` | `Object.prototype.polluted` stays `undefined`, only visitor keys visited | `for..in` enumerates `__proto__` → potential `polluted = true` if handler writes | SEC-03 |
| **Code injection via `espree`?** not direct, but **malicious JS that exploits `raw` includes** | `var x="; process.exit(1); "` value contains code-like string | treated as data, not executed, `raw.includes` only | no exec, but if fixer did `eval(raw)` would be critical | SEC-04 |
| **DoS large file** | `node -e "fs.writeFileSync('big.js', 'var a=1;\\n'.repeat(100000))"` then `node src/index.js --file big.js` | <2 s, heap <300 MB, iteratively traversed | `RangeError: Maximum call stack size exceeded` | SEC-05 |
| **DoS deep nesting** | `let x=${'('.repeat(10000)}1${')'.repeat(10000)};` | catch stack overflow or iterative stack, graceful error | crash | SEC-06 |
| **ENOENT** | `--file not-exist.js` | `chalk.red ENOENT` + exit 2, not raw stack | uncaught throw | REL-01 |
| **SyntaxError** | `var a =` | catch parse error, `Parse error: Unexpected end` + exit 1 | uncaught `SyntaxError` | REL-02 |
| **EACCES write** | `chmod 444 .` then run | catch write error, exit 2 | uncaught | REL-03 |
| **False negative** (var rule) | `var a=1;` never reassigned | reports `use const` + generates `const a=1;` | silent (B02) | CORR-01 |
| **False positive** (single-quote directive) | `"use strict"; var a=1` | maybe exempt directive | flags incorrectly | CORR-02 |
| **Column off-by-one** | `var a="h"` column of `"` is 6 (0-based) → reported col 7 | `loc.start.column+1` | reports col 6 or 8 | CORR-03 |
| **Windows path colon** | `C:\a\b.js` location string `C:\a\b.js:1:1` split | not split on drive colon | mis-parsed | CORR-04 |

---

## 6. Master Test Plan — Cases with ID, Preconditions, Steps, Expected

> **Convention:** `ID` prefix = `UNIT-` isolated, `INT-` pipeline, `E2E-` CLI black-box, `SEC-`, `REL-`, `CORR-`, `BVA-`. All **must fail** today (0% coverage) and **pass** after P0 fixes.

### 6.1 Unit — CLI & Path

| ID | Title | Preconditions | Steps | Expected |
|----|-------|---------------|-------|----------|
| **UNIT-CLI-01** | parseArgs unknown option throws friendly | Node 25, `import {parseArgs}` available | Call `getFilePathFromCLI(["node","index.js","--unknown"])` mocked | catch logs `chalk.red("Please provide valid file path")` to stderr, `process.exitCode=1` not throw `ReferenceError` |
| **UNIT-CLI-02** | missing `chalk` import regression | source file has `import chalk` | Static: `fs.readFileSync("src/index.js","utf8").includes("import chalk")` | true — prevents B01 |
| **UNIT-CLI-03** | module import does not auto-run | `src/index.js` guarded by `import.meta.url` | `await import("./src/index.js")` in test, spy `fs.readFileSync` | no call |
| **UNIT-PATH-01** | basename `.js` stripped | `filePath="target/error.js"` | `path.parse`-based `getOutputPath(filePath)` | `"error.linted.js"` in `cwd` |
| **UNIT-PATH-02** | `.jsx` double extension | `filePath="src/component.jsx"` | `getOutputPath` | `"component.linted.js"` not `"component.jsx.linted.js"` |
| **UNIT-PATH-03** | absolute Windows `C:\proj\a.js` | Windows path | `getOutputPath("C:\\proj\\a.js")` | `"a.linted.js"` (cwd) and location `a.js:1:1` relative not absolute leak |
| **UNIT-PATH-04** | no extension `Makefile` | extless file | `getOutputPath("Makefile")` | `"Makefile.linted.js"` |
| **UNIT-PATH-05** | traversal `../../etc/passwd` | `filePath="../../etc/passwd"` | `resolveAndValidate(filePath, cwd)` | throws `Path outside cwd` or `ENOENT` not reads |
| **UNIT-PATH-06** | 255-char filename | max length | `getOutputPath("a".repeat(255)+".js")` | succeeds or `ENAMETOOLONG` handled |

### 6.2 Unit — Single-Quote Rule (`#handleLiteral`)

| ID | Preconditions | Input AST snippet | Steps | Expected diagnostics + fix |
|----|---------------|-------------------|-------|----------------------------|
| **LIT-01** | espree `loc:true, raw:true` | `var a="hi"` | `processor.process(parse(code))` | 1 error `singleQuote` at `1:7`, `ast` `Literal` mutated `raw="'hi'"`, `astring.generate` outputs `'hi'` |
| **LIT-02** | same | `var a='hi'` | process | 0 errors, `raw` untouched `'hi'` |
| **LIT-03** | numeric | `var a=123` | process | 0 errors (`typeof value !== string`) |
| **LIT-04** | `raw` undefined (simulate acorn) | `{type:"Literal", value:"hi", raw:undefined}` | call `#handleLiteral` directly or mock | no throw, no error |
| **LIT-05** | mixed `"it's"` | `var a="it's"` | process | 1 error, fix `'it\'s'` escaped |
| **LIT-06** | unicode | `var a="Hello 🌍"` | process | 1 error, fix `'Hello 🌍'` preserved |
| **LIT-07** | empty `""` | `var a=""` | process | 1 error, fix `''` |
| **LIT-08** | template literal | `` var a=`hi ${x}` `` | process (`TemplateLiteral` node, not `Literal`) | 0 errors |
| **LIT-09** | directive `"use strict"` at Program top | `"use strict"; var a="hi"` | process | 1 or 0? Document decision; if flagged then 2 errors; if exempt then 1 (second only). Test must pin decision. |
| **LIT-10** | comment with quotes `// "hi"` | `// "hi"\nvar a="hi"` | espree `comment:true` parse → process | quotes inside comment not counted? current `Literal` only so comment ignored — 1 error only for real literal |
| **LIT-11** | regression astring re-emits double | `var a="hi"` | process then `astring.generate(ast)` | output contains `'hi'` not `"hi"` |

### 6.3 Unit — `var`→`const`/`let` Rule

| ID | Preconditions | Code | Steps | Expected |
|----|---------------|------|-------|----------|
| **VAR-01** | B02 fix (`VariableDeclaration` capital) | `var a=1` | process | error `use "const" instead of "var"` at 1:1, `kind==="const"` |
| **VAR-02** | — | `let b=1` | process | 0 errors, `kind` stays `let` (no `checkNeverChanged` mutates let) |
| **VAR-03** | — | `const c=1` | process | 0 errors |
| **VAR-04** | — | `var a=1; a=2` | process | 1 error `use "let" instead of "var"` (not const), final `kind==="let"` |
| **VAR-05** | — | `var o={}; o.x=1` | process | 1 error `use "const"` (member only) → `const` |
| **VAR-06** | — | `var o={}; o.x=1; o=2` | process | 1 error? Should be `let` (const→let flip) — assert final `let` and exactly 1 error (not 2) |
| **VAR-07** | — | `var a=1, b=2` | process | 2 errors? Or shared ref bug: both `const`? Pin: `a` const, `b` const → 2 diagnostics. Actual before fix: 0 |
| **VAR-08** | destructuring | `var {x}=o` | process | no crash; either 1 const or handled gracefully (assert no `TypeError id.name`) |
| **VAR-09** | shadowing | `var x=1; function f(){var x=2; x=3}` | process | 2 distinct scopes: global `x` const, inner `x` let? Or collisions? Assert current buggy collides, after scope fix distinct. |
| **VAR-10** | UpdateExpression | `var x=1; x++` | process | should be `let` but currently 0 → document gap; expect `let` after fix for `UpdateExpression` handling |
| **VAR-11** | read only | `var x=1; console.log(x)` | process | `const` (never reassigned) |
| **VAR-12** | already let reassigned idempotent | `let x=1; x=2; x=3` | process | 0 errors (already let) |
| **VAR-13** | chain `a.b.c=1` | `var o={}; o.a.b=1` | process | `varName` extraction handles or gracefully skip (no crash) |
| **VAR-14** | computed | `var arr=[]; arr[0]=1` | process | `const arr` (member) |
| **VAR-15** | fix preserved via `astring` | `var x=1; x=2` | process then generate | output `let x=1; x=2` |

### 6.4 Unit — Traversal & Reporter

| ID | Preconditions | Steps | Expected |
|----|---------------|-------|----------|
| **TRAV-01** | hook map correct casing | `parse("var a=1")` → `process` spy hooks | `VariableDeclaration` called 1, `Literal` 1, not `variableDeclaration` |
| **TRAV-02** | visitorKeys vs for..in | `Program` with `loc:{line:1,column:0}` | `loc` not traversed as node (spy not called with `type: undefined`) |
| **TRAV-03** | stack overflow | deep nesting 10k `&&` | no `RangeError`, iterative stack succeeds |
| **REP-01** | sort numeric | `errors=[{loc:"a:10:1"},{loc:"a:2:1"}]` | sorted `2:1` before `10:1` |
| **REP-02** | Windows colon | `errorLocation="C:\\a\\b.js:10:1"` | sort not NaN, split correctly via `slice(-2)` or stored line/col |
| **REP-03** | Map vs Array duplicate | two errors same `1:1` | both preserved (array length 2) |
| **REP-04** | chalk formatting | spy `console.error` | called with `chalk.red("Error:")` + `chalk.gray(loc)` |
| **REP-05** | astring comment preservation | `code="// hi\nvar a=1"` with `comment:true` | generated code includes `// hi` or decision documented |

### 6.5 Integration (Parse → Process → Report → Write)

| ID | Preconditions | Steps | Expected |
|----|---------------|-------|----------|
| **INT-01** | file exists `target/error.js` | `main({argv:["node","index.js","--file","target/error.js"]})` with temp `cwd` | writes `error.linted.js` snapshot matches expected (10 fixes) |
| **INT-02** | ENOENT | `argv --file not-exist.js` | stderr `ENOENT` chalk red, exit 2, no uncaught |
| **INT-03** | SyntaxError | temp file `var a =` | stderr `Parse error ...` exit 1 |
| **INT-04** | empty file | temp `""` | 0 errors, empty `a.linted.js`, exit 0 |
| **INT-05** | large 10k lines | `var a0=1;...` 10k lines | <1 s, writes ok, exit 0 or 1 if errors |
| **INT-06** | fixture regression snapshot | diff `target/error.js` vs `expected.linted.js` | 10 diagnostics, 10 fixes, 4 comments preserved |

### 6.6 E2E CLI (Child Process Black-Box)

| ID | Command | Expected stdout | Expected stderr | Exit |
|----|---------|-----------------|-----------------|------|
| **E2E-01** | `node src/index.js` (no file) | — | `Error: Please provide valid file` red | 1, no `ReferenceError: chalk` |
| **E2E-02** | `node src/index.js -f target/error.js` (short alias) | `Linting completed with 10 errors` + `Code fixed` | 10× `Error: ...` `target/error.js:line:col` sorted | 1 (errors) |
| **E2E-03** | `node src/index.js --file target/error.js` | same as -f | same | 1 |
| **E2E-04** | `node src/index.js --file does-not-exist.js` | — | `ENOENT` | 2 |
| **E2E-05** | `node src/index.js --file "empty.js"` (0 bytes) | `without errors` green | — | 0, `empty.linted.js` exists |
| **E2E-06** | `--help` (to-be-implemented) | help text | — | 0 |
| **E2E-07** | malformed JS | — | `Parse error` + loc | 1 |
| **E2E-08** | direct bin `npx eslint-clone --file target/error.js` (shebang) | same | same | 1, requires `#!/usr/bin/env node` + `chmod +x` |

### 6.7 Security / Fuzz

| ID | Vector | Expected |
|----|--------|----------|
| **SEC-FUZZ-01** | `fast-check` random string → `espree.parse` wrapper must not throw uncaught | either parse succeeds or catch returns diagnostics with `SyntaxError` |
| **SEC-FUZZ-02** | random file path with `../` , `%2e%2e`, null byte `\x00`, `C:\...` | validated inside `cwd` or ENOENT, not arbitrary read |

---

## 7. Reference Implementation — Node Native & Vitest Snippets

> **Principle:** *Automation first* — copy-paste ready, no extra deps for `node:test`, minimal for Vitest. Covers both requested runners.

### 7.1 Harness Setup

**Option A — Node native (zero deps, Node ≥18)**

```js
// package.json
{ "scripts": { "test:node": "node --test --test-coverage test/**/*.test.js" } }
// node --test supports --test-coverage via c8 under the hood in 22+
```

**Option B — Vitest (recommended)**

```bash
npm i -D vitest @vitest/coverage-v8 fast-check
# vitest.config.js
import {defineConfig} from "vitest/config";
export default defineConfig({
  test: { include: ["test/**/*.test.js"], coverage: { provider:"v8", lines:80, branches:80, functions:80 } }
});
```

### 7.2 RuleTester Mini-Harness (Linter-Style)

```js
// test/helpers/ruleTester.js  (works with both runners)
import * as espree from "espree";
import SyntaxTreeProcessor from "../../src/syntaxTreeProcessor.js";
import * as astring from "astring";

export function parse(code, opts={ecmaVersion:2024, loc:true, range:true, comment:true, tokens:true, sourceType:"module"}) {
  return espree.parse(code, opts);
}
export function lint(code, filePath="test.js") {
  const ast = parse(code);
  const proc = new SyntaxTreeProcessor(filePath);
  const errors = proc.process(ast);
  const fixed = astring.generate(ast); // to assert fix; use recast if preserving comments
  return { errors, fixed, ast };
}
export function assertInvalid({code, expectedErrors, expectedFixed}) {
  const {errors, fixed} = lint(code);
  if (errors.length !== expectedErrors) throw new Error(`expected ${expectedErrors} errors, got ${errors.length}: ${JSON.stringify(errors)}`);
  if (expectedFixed !== undefined && fixed.trim() !== expectedFixed.trim()) {
    throw new Error(`fixed mismatch\n---expected\n${expectedFixed}\n---got\n${fixed}`);
  }
  return errors;
}
export function assertValid(code) {
  const {errors} = lint(code);
  if (errors.length) throw new Error(`expected 0 errors, got ${errors.map(e=>e.message).join("; ")}`);
}
```

### 7.3 Unit — Single-Quote Rule (Vitest)

```js
// test/unit/singleQuote.test.js
import { describe, it, expect } from "vitest";
import { lint } from "../helpers/ruleTester.js";

describe("singleQuote rule", () => {
  it("reports double quotes and fixes to single", () => {
    const { errors, fixed } = lint('var a = "hi"');
    expect(errors).toHaveLength(1);
    expect(errors[0].message).toMatch(/single quotes/);
    expect(fixed).toContain("'hi'"); // requires B03 fix: node.raw mutated
    expect(fixed).not.toContain('"hi"');
  });
  it("does NOT report single quotes", () => {
    const { errors } = lint("var a = 'hi'");
    expect(errors).toHaveLength(0);
  });
  it("ignores template literals", () => {
    const { errors } = lint("var a = `hi ${x}`");
    expect(errors).toHaveLength(0);
  });
  it("handles escaped single inside double", () => {
    const { errors, fixed } = lint('var a = "it\'s"');
    expect(errors).toHaveLength(1);
    expect(fixed).toContain("'it\\'s'"); // escaping
  });
  it("handles unicode/emoji", () => {
    const { errors, fixed } = lint('var a = "Hello 🌍"');
    expect(errors).toHaveLength(1);
    expect(fixed).toContain("'Hello 🌍'");
  });
  it("reports each literal once, Map-vs-Array duplicate not lost", () => {
    const { errors } = lint('var a = "hi"; var b = "ho"'); // same line? use 2 lines with same col?
    // place both on line 1 col 9 via synthetic, but realistic 2 lines:
    expect(errors).toHaveLength(2);
  });
  it("column is 1-based human", () => {
    const { errors } = lint('var a = "hi"');
    // " is at column 8 (0-based) → reported column 9? But loc.start of Literal is at quote start.
    // espree Literal loc.start column for "hi" at 8 (0-based), +1 => 9
    expect(errors[0].errorLocation).toMatch(/:1:9$/);
  });
});
```

### 7.4 Unit — Single-Quote (Node native `node:test`)

```js
// test/unit/singleQuote.node.test.js
import { describe, it } from "node:test";
import assert from "node:assert/strict";
import * as espree from "espree";
import SyntaxTreeProcessor from "../../src/syntaxTreeProcessor.js";

function lint(code){
  const ast = espree.parse(code, {ecmaVersion:2024, loc:true, sourceType:"module"});
  const p = new SyntaxTreeProcessor("test.js");
  return {errors: p.process(ast), ast};
}

describe("singleQuote — node:test", () => {
  it("flags double, not single", () => {
    assert.equal(lint('var a="hi"').errors.length, 1);
    assert.equal(lint("var a='hi'").errors.length, 0);
  });
  it("value non-string ignored", () => {
    assert.equal(lint('var a=123').errors.length, 0);
  });
  it("empty double quotes flagged", () => {
    assert.equal(lint('var a=""').errors.length, 1);
  });
});
```

### 7.5 Unit — Var → Const/Let (Vitest)

```js
// test/unit/preferConstLet.test.js
import { describe, it, expect } from "vitest";
import { lint } from "../helpers/ruleTester.js";

describe("prefer const/let", () => {
  it("var never reassigned → const", () => {
    const { errors, fixed } = lint("var a = 1");
    expect(errors).toHaveLength(1);
    expect(errors[0].message).toMatch(/const.*var/);
    expect(fixed).toMatch(/const a = 1/);
  });
  it("var reassigned → let", () => {
    const { errors, fixed } = lint("var a = {}; a = 2");
    expect(errors).toHaveLength(1);
    expect(errors[0].message).toMatch(/let.*var/);
    expect(fixed).toMatch(/let a = {}/);
  });
  it("var member-only mutation → const", () => {
    const { errors, fixed } = lint("var o = {}; o.x = 1");
    expect(errors).toHaveLength(1);
    expect(fixed).toMatch(/const o = {}/);
  });
  it("var member then reassigned → let (const→let flip)", () => {
    const { errors, fixed } = lint("var o = {}; o.x = 1; o = 2");
    expect(errors).toHaveLength(1);
    expect(fixed).toMatch(/let o = {}/);
  });
  it("let already → no error", () => {
    const { errors } = lint("let a = 1; a = 2");
    expect(errors).toHaveLength(0);
  });
  it("multi declarators var a,b → both const", () => {
    const { errors, fixed } = lint("var a = 1, b = 2");
    expect(errors).toHaveLength(2);
    expect(fixed).toMatch(/const a = 1, b = 2/); // after shared-ref fix, single declaration const
  });
  it("shadowing: global + function var x collide → scope-aware", () => {
    const code = "var x = 1; function f(){ var x = 2; x = 3 }";
    const { errors } = lint(code);
    // buggy Map collision would be 1 error, correct is 1 for global const + 1 for inner let = 2
    expect(errors.length).toBe(2);
  });
  it("destructuring does not crash", () => {
    const { errors } = lint("var {a} = obj");
    // either 1 const or 0 with graceful skip — assert no throw
    expect(() => lint("var {a} = obj")).not.toThrow();
  });
  it("UpdateExpression x++ should be let", () => {
    const { errors, fixed } = lint("var x = 1; x++");
    expect(errors).toHaveLength(1);
    expect(fixed).toMatch(/let x/);
  });
});
```

### 7.6 Unit — Traverse Dispatch (Regression for B02)

```js
// test/unit/traverse.test.js
import { describe, it, expect, vi } from "vitest";
import * as espree from "espree";
import SyntaxTreeProcessor from "../../src/syntaxTreeProcessor.js";

describe("traverse hook casing", () => {
  it("VariableDeclaration hook fires (B02 regression)", () => {
    const ast = espree.parse("var a = 1", {ecmaVersion:2024, loc:true, sourceType:"module"});
    const proc = new SyntaxTreeProcessor("test.js");
    // spy via getVariablesForTest seam after processing
    const errors = proc.process(ast);
    const vars = proc.getVariablesForTest ? proc.getVariablesForTest() : [];
    // if hook lowercased, vars empty → fail
    expect(vars.length).toBeGreaterThan(0);
    expect(errors.length).toBe(1);
  });
  it("for..in does not enumerate loc", () => {
    const ast = espree.parse("var a = 1", {ecmaVersion:2024, loc:true, sourceType:"module"});
    const visitedTypes = [];
    const origTraverse = SyntaxTreeProcessor.prototype.process;
    // lightweight: count Literal + VariableDeclaration, not loc
    const proc = new SyntaxTreeProcessor("test.js");
    proc.process(ast);
    // assert only 3 node types visited, not loc objects
    // (implement by patching #traverse if exposed, or via spy)
  });
  it("handles deep chain without stack overflow", () => {
    const deep = "a && ".repeat(5000) + "b";
    const ast = espree.parse(deep, {ecmaVersion:2024, loc:true, sourceType:"module"});
    const proc = new SyntaxTreeProcessor("test.js");
    expect(() => proc.process(ast)).not.toThrow();
  });
});
```

### 7.7 Unit — Reporter Sort & Windows Path

```js
// test/unit/reporter.test.js
import { describe, it, expect, vi } from "vitest";
import Reporter from "../../src/reporter.js";
import fs from "node:fs";
import * as astring from "astring";

describe("Reporter.sort", () => {
  it("sorts numeric line 2 before 10", () => {
    const errors = [
      { message:"m", errorLocation:"a.js:10:1", line:10, column:1 },
      { message:"m", errorLocation:"a.js:2:1", line:2, column:1 },
    ];
    const spy = vi.spyOn(console, "error").mockImplementation(()=>{});
    const writeSpy = vi.spyOn(fs, "writeFileSync").mockImplementation(()=>{});
    const genSpy = vi.spyOn(astring, "generate").mockReturnValue("// fixed");
    Reporter.report({ errors, ast: {type:"Program", body:[]}, outputFilePath: "/tmp/out.js" });
    expect(spy.mock.calls[0][0]).toContain("a.js:2:1"); // first logged is line 2
    spy.mockRestore(); writeSpy.mockRestore(); genSpy.mockRestore();
  });
  it("Windows path C:\\ with colon not NaN", () => {
    const errors = [
      { message:"m", errorLocation:"C:\\a\\b.js:10:1" },
      { message:"m", errorLocation:"C:\\a\\b.js:2:1" },
    ];
    // if split(":").slice(1) naive, first element is "\\a\\b.js" -> NaN
    // fixed implementation should use stored line/col or slice(-2)
    // assert not throw and order correct
  });
});
```

### 7.8 Integration — File → Parse → Process → Write (with tmp FS)

```js
// test/integration/pipeline.test.js
import { describe, it, expect, beforeEach, afterEach } from "vitest";
import fs from "node:fs";
import path from "node:path";
import os from "node:os";

describe("pipeline integration", () => {
  let tmp;
  beforeEach(()=> tmp = fs.mkdtempSync(path.join(os.tmpdir(), "eslint-clone-")));
  afterEach(()=> fs.rmSync(tmp, {recursive:true, force:true}));

  it("lint fixture target/error.js → expected snapshot", async () => {
    const code = fs.readFileSync("target/error.js","utf8");
    const { lint } = await import("../helpers/ruleTester.js");
    const { errors, fixed } = lint(code, "target/error.js");
    expect(errors).toHaveLength(10); // 7 quotes + 3 var
    expect(fixed).toContain("const text = 'Hello World'");
    expect(fixed).toContain("const neverAssigned");
    expect(fixed).toMatch(/let tobeReassigned/);
    // comments preserved after espree comment:true + recast
    expect(fixed).toContain('// text = "123"');
  });

  it("ENOENT handled", async () => {
    const { main } = await import("../../src/index.js");
    // inject mocked fs that throws ENOENT
    // or spawn child: spawnSync("node", ["src/index.js","--file","nope.js"])
  });
});
```

### 7.9 E2E — Child Process (Node native)

```js
// test/e2e/cli.test.js
import { describe, it } from "node:test";
import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import fs from "node:fs";
import path from "node:path";
import os from "node:os";

describe("CLI E2E", () => {
  it("missing file → exit 1, chalk not ReferenceError", () => {
    const r = spawnSync("node", ["src/index.js"], {encoding:"utf8"});
    assert.equal(r.status, 1);
    assert.match(r.stderr, /Please provide a valid file path/);
    assert.doesNotMatch(r.stderr, /ReferenceError/);
    assert.doesNotMatch(r.stderr, /chalk is not defined/);
  });
  it("-f short alias works", () => {
    const r = spawnSync("node", ["src/index.js","-f","target/error.js"], {encoding:"utf8"});
    assert.equal(r.status, 1); // errors → exit 1 after fix
    assert.match(r.stderr, /single quotes/);
  });
  it("--file works, sorts errors, writes .linted.js", () => {
    const tmp = fs.mkdtempSync(path.join(os.tmpdir(),"e2e-"));
    const out = path.join(tmp, "out.js");
    // copy fixture to tmp to avoid overwriting real error.linted.js
    fs.copyFileSync("target/error.js", path.join(tmp,"error.js"));
    const r = spawnSync("node", ["src/index.js","--file", path.join(tmp,"error.js")], {encoding:"utf8", cwd: tmp});
    assert.equal(r.status, 1);
    const linted = fs.readFileSync(path.join(tmp,"error.linted.js"),"utf8");
    assert.match(linted, /const|let/);
    assert.doesNotMatch(linted, /var text/);
  });
  it("empty file → exit 0", () => {
    const tmp = fs.mkdtempSync(path.join(os.tmpdir(),"e2e-"));
    const file = path.join(tmp,"empty.js"); fs.writeFileSync(file,"");
    const r = spawnSync("node", ["src/index.js","--file",file], {encoding:"utf8"});
    assert.equal(r.status, 0);
    assert.match(r.stdout, /without errors/);
  });
  it("SyntaxError → exit 1 with parse message", () => {
    const tmp = fs.mkdtempSync(path.join(os.tmpdir(),"e2e-"));
    const file = path.join(tmp,"bad.js"); fs.writeFileSync(file,"var a =");
    const r = spawnSync("node", ["src/index.js","--file",file], {encoding:"utf8"});
    assert.equal(r.status, 1);
    assert.match(r.stderr, /Parse error|Unexpected/);
  });
});
```

### 7.10 Snapshot — Fixture `target/error.js` Expected Output

```js
// test/snapshots/error.linted.expected.js
const text = 'Hello World' + '! :D';
const neverAssigned = {};
neverAssigned.name = 'Samuel Ricardo';
let tobeReassigned = {};
tobeReassigned = {
  name: 'ana'
};
tobeReassigned.name = 1;
tobeReassigned = 0;
tobeReassigned = {
  name: 'ana'
};
// text = "123"
// text = "123"
// text = "123"
// text = "123"
let result = test.split(',').map(letter => letter.toUpperCase()).join('.');
console.log(result);
```
Assert via:
```js
expect(fixed).toEqual(fs.readFileSync("test/snapshots/error.linted.expected.js","utf8"));
```

---

## 8. Property-Based & Mutation Testing

### 8.1 Property-Based (fast-check)

```js
// test/property/properties.test.js
import { describe, it, expect } from "vitest";
import * as fc from "fast-check";
import { lint } from "../helpers/ruleTester.js";
import * as espree from "espree";

describe("properties — linter invariants", () => {
  it("idempotent: lint(lint(code).fixed) = lint(code).fixed", () => {
    fc.assert(fc.property(fc.string({minLength:0, maxLength:500}), (code) => {
      try {
        const first = lint(code);
        const second = lint(first.fixed);
        expect(second.fixed).toBe(first.fixed);
      } catch(e){
        // only SyntaxError allowed
        expect(e.message).toMatch(/Unexpected|SyntaxError/);
      }
    }), {numRuns: 200});
  });
  it("no fix introduces SyntaxError", () => {
    fc.assert(fc.property(fc.string(), (code) => {
      try {
        const {fixed} = lint(code);
        expect(() => espree.parse(fixed, {ecmaVersion:2024, loc:true, sourceType:"module"})).not.toThrow();
      } catch(e){
        // original SyntaxError is okay
        expect(e).toBeDefined();
      }
    }));
  });
  it("quote rule never increases double count", () => {
    fc.assert(fc.property(fc.string(), (s) => {
      const code = `var a = "${s.replace(/"/g,'\\"')}"`;
      const {fixed} = lint(code);
      const doubleCountBefore = (code.match(/"/g)||[]).length;
      const doubleCountAfter = (fixed.match(/"(?=[^']*'[^']*")/g)||[]).length; // rough
      expect(doubleCountAfter).toBeLessThanOrEqual(doubleCountBefore);
    }));
  });
  it("errorLocation column is 1-based and within line length", () => {
    fc.assert(fc.property(fc.string({minLength:1, maxLength:20}), (id) => {
      const code = `var ${id} = "hi"`;
      const {errors} = lint(code);
      errors.forEach(e => {
        const col = Number(e.errorLocation.split(":").at(-1));
        expect(col).toBeGreaterThan(0);
        expect(col).toBeLessThanOrEqual(code.length+1);
      });
    }));
  });
});
```

**JS-generator-aware variant** (better signal than random strings): generate valid AST → `astring.generate` → lint.

```js
const jsArb = fc.oneof(
  fc.constant('var a = "hi"'),
  fc.constant('var o={}; o.x=1'),
  fc.constant('var x=1; x=2'),
  fc.constant('let a = `hi ${x}`'),
  fc.record({ type: fc.constant("Literal"), value: fc.string(), raw: fc.string() })
);
```

### 8.2 Mutation Testing (StrykerJS)

```bash
npm i -D @stryker-mutator/core @stryker-mutator/vitest-runner
# stryker.config.json
{
  "packageManager": "npm",
  "reporters": ["html","clear-text","progress"],
  "testRunner": "vitest",
  "coverageAnalysis": "perTest",
  "mutate": ["src/**/*.js"],
  "thresholds": { "high": 80, "low": 60, "break": 70 },
  "vitest": { "configFile": "vitest.config.js" }
}
# npm run test:mutation  → html report coverage/mutation
```

**Key mutants this harness must kill (if tests weak, they survive):**

| Mutant | File:Line | If Survives → Test Gap |
|--------|-----------|------------------------|
| `includes('"')` → `includes("'")` | `syntaxTreeProcessor.js:29` | LIT no single vs double distinction |
| `"variableDeclaration"` → `"VariableDeclaration"` (already mutant) | 113 | TRAV does not assert hook fires |
| `column+1` → `column` | `#storeError` 25 | CORR column off-by-one not asserted |
| `for..in` → `Object.keys().forEach` | `traverse` 95 | not testing prototype pollution / loc enumeration |
| `aLine - bLine` → `aLine + bLine` | `reporter.js:12` | REP sort not numeric tested |
| `Map.set` → `Array.push` | `storeError` | duplicate at same loc not asserted |
| `node.kind = "const"` → `node.kind = "let"` | `checkNeverChanged` | VAR const vs let not distinguished |
| `!file` → `!!file` | `index.js:20` | CLI missing file not tested |
| Remove `chalk` import | `index.js:1` | CLI error path not executed |
| `astring.generate` → `""` | `reporter.js:23` | snapshot not asserted |

**Target:** Mutation score ≥70%. Today 0% because 0 mutants killed (0 tests).

---

## 9. Test Data & Fixtures Strategy

### 9.1 Fixture Catalog

```
test/fixtures/
  empty.js               // ""
  single-quote/
    double.js            // var a="hi"
    single.js            // var a='hi'
    mixed.js             // var a="it's"
    unicode.js           // var a="Hello 🌍"
    template.js          // var a=`hi ${x}`
    directive.js         // "use strict"; var a="hi"
  var-const-let/
    never.js             // var a=1
    reassign.js          // var a=1; a=2
    member-const.js      // var o={}; o.x=1
    member-then-reassign.js // var o={}; o.x=1; o=2
    multi-declarator.js  // var a=1,b=2
    shadow.js            // var x=1; function f(){var x=2; x=3}
    destructure.js       // var {a}=o; var [x]=arr
    update.js            // var x=1; x++
    loop.js              // for(var i=0;;)
  edge/
    100k-lines.js        // generated, not committed (git-lfs or generate in beforeAll)
    deep-nesting.js      // 10k && chain
    comments.js          // // "hi" + var a="hi"
    windows-path.js      // used to test reporter sort with C:\
```

Each fixture paired with `.expected.js` snapshot or `.json` diagnostics:

```js
// test/fixtures/var-const-let/never.js
var a = 1
// test/fixtures/var-const-let/never.js.expected.json
{"errors":[{"message":"use \"const\" instead of \"var\"","line":1,"col":1}], "fixed":"const a = 1\n"}
// test/fixtures/var-const-let/never.js.expected.js
const a = 1
```

### 9.2 Deterministic vs Generated

- Commit small fixtures (<100 LOC) for snapshot diff readability.
- Generate large fixtures (`100k-lines.js`) in `beforeAll` to avoid repo bloat; cache in `tmp`.

---

## 10. CI, Coverage & Quality Gates

### 10.1 Coverage Collection

```bash
# Vitest
vitest run --coverage --coverage.thresholds.lines=80 --coverage.thresholds.branches=80
# Node native
node --test --experimental-test-coverage test/**/*.node.test.js
# Reporters: lcov → Codecov, html → docs/coverage
```

**Gate:** PR blocked if `lines <80 || branches <80`. Currently `0%` → block.

**Per-file thresholds for linter (stricter):**

```js
// vitest.config.js thresholds
coverage: {
  thresholds: {
    "src/syntaxTreeProcessor.js": { branches: 85 }, // core logic
    "src/reporter.js": { branches: 80 },
    "src/index.js": { branches: 80 }
  }
}
```

### 10.2 GitHub Actions Matrix

```yaml
# .github/workflows/ci.yml
name: CI
on: [push, pull_request]
jobs:
  test:
    strategy:
      matrix: { node: [18,20,22,25], os: [ubuntu-latest, windows-latest] }
      fail-fast: false
    runs-on: ${{ matrix.os }}
    steps:
      - uses: actions/checkout@v4
      - uses: actions/setup-node@v4
        with: { node-version: ${{matrix.node}}, cache: npm }
      - run: npm ci
      - run: npm run lint:of-the-linter || true # dogfooding once fixed
      - run: npm test -- --coverage
      - run: npm run test:e2e # spawnSync tests need windows + ubuntu
      - uses: codecov/codecov-action@v4
        with: { files: ./coverage/lcov.info }
      - name: mutation
        if: matrix.node == 25 && matrix.os == 'ubuntu-latest'
        run: npm run test:mutation
```

**Windows job** catches `C:\` colon bug, `path.join` vs `path.posix`, and `\r\n` loc handling.

### 10.3 Lint the Linter (Dogfooding)

Once P0 fixes ship, CI runs:

```bash
node src/index.js --file src/syntaxTreeProcessor.js
# should be 0 errors (self consistent quotes + const/let)
```

### 10.4 Definition of Done — Test Evidence Required for Sign-Off

Per `story-dod-checklist.md`, this story is **🔴 Not Done** until:

| DoD Item | Evidence Required | Current | Gate |
|----------|-------------------|---------|------|
| Unit tests 80%+ branches | `coverage/lcov.info` + `vitest --coverage` badge | 0% | ❌ |
| Integration tests | `test/integration` passing, fixtures diff green | none | ❌ |
| All tests passing, CI green | Actions badge `passing` on `main` for 4 Node versions × 2 OS | no CI | ❌ |
| Manual smoke | `node src/index.js --file target/error.js` produces 10 fixes, 7→10 errors, comments preserved | 7 errors, 0 fixes, comments stripped | ❌ |
| Code review approved | Tiago + Carla approvals, B01-B15 resolved | code-review.md filed but no fixes | ❌ |
| Docs updated | `docs/testing.md` (this file) + `docs/analysis/quality-report.md` + README `--help`, `--fix` | this file new | ⏳ |
| No unagreed tech debt | Bugs B01-B15 filed as backlog or fixed, ADR for `astring`→`recast` decision | ADRs exist but not implemented | ❌ |

---

## 11. Appendices

### A. Current vs Expected — `target/error.js` Diagnostics Dump

| Loc | Code | Current Diagnostic | Expected Diagnostic | Fix Current | Fix Expected |
|-----|------|--------------------|---------------------|-------------|--------------|
| 1:12 | `"Hello World"` | singleQuote ✅ | singleQuote ✅ | `"` ❌ still `"` | `'Hello World'` |
| 1:28 | `"! :D"` | singleQuote ✅ | singleQuote ✅ | `"` ❌ | `'! :D'` |
| 4:23 | `"Samuel Ricardo"` | singleQuote ✅ | singleQuote + `var neverAssigned→const` (dual at 3:1) | `"` ❌ | `'Samuel Ricardo'` + `const neverAssigned` |
| 8:22 | `"ana"` | singleQuote ✅ | singleQuote | `"` ❌ | `'ana'` |
| 11:22 | `"ana"` | singleQuote ✅ | singleQuote | `"` ❌ | `'ana'` |
| 19:10 | `","` | singleQuote ✅ | singleQuote | `","` ❌ | `','` |
| 21:10 | `"."` | singleQuote ✅ | singleQuote | `"."` ❌ | `'.'` |
| 1:1 | `var text` | ❌ missing (B02) | `use const` | `var` ❌ | `const` |
| 3:1 | `var neverAssigned` | ❌ missing | `use const` | `var` ❌ | `const` |
| 6:1 | `var tobeReassigned` | ❌ missing | `use let` | `var` ❌ | `let` |

Total: **7 reported vs 10 expected**, 0 fixed vs 10 expected.

### B. Quick Smoke Script (Manual)

```bash
# save as scripts/smoke.sh
set -e
npm ci
rm -f error.linted.js
node src/index.js --file target/error.js 2>stderr.txt 1>stdout.txt || true
echo "=== stderr ==="; cat stderr.txt
echo "=== stdout ==="; cat stdout.txt
echo "=== diff ==="; diff -u target/error.js error.linted.js || true
grep -c "single quotes" stderr.txt | xargs echo "quote errors:"
grep -c "const.*var\|let.*var" stderr.txt | xargs echo "var errors:"
# assert 10 errors after fix: test -eq 10
ls -l error.linted.js
cat error.linted.js
```

### C. Glossary

- **ESTree** — JS AST spec (`Program`, `VariableDeclaration` capital V, `Literal`)
- **Rule** — self-contained diagnostic: `context.report({node, message, fix})` (ESLint contract) vs clone's `#handle*`
- **Fixer** — collects `{range, text}` edits, applied transactionally (clone mutates `node.kind` directly)
- **RuleTester** — harness: `RuleTester.run("rule", Rule, {valid:[], invalid:[{code, errors, output}]})`
- **BVA** — Boundary Value Analysis, `a-1, a, a+1, b-1, b, b+1`
- **Mutation score** — % of mutants killed; high coverage ≠ high mutation score (clone currently 0/0)

### D. Open Questions for PO/Architect (Wilson/Tiago)

1. **Should `astring` be replaced by `recast`?** `astring` is lossy (comments, quote style). `recast` preserves formatting via `range` + `comment:true`, enabling real single-quote fix without `raw` mutation. ADR-002 recommends re-evaluate.
2. **Should quote fixer use `raw` mutation or `SourceCodeFixer` range edits?** Real ESLint uses `fixer.replaceText(node, "'"+value+"'")`. Clone mutating `raw` is brittle for escaping.
3. **Scope manager scope?** Minimal `Map<name,meta>` vs `eslint-scope`? Shadowing bug needs per-scope store even for demo.
4. **Exit code contract:** ESLint `0 clean, 1 errors, 2 crash`. Clone currently always `0`. Align?

---

> **Carla’s adversarial closing:** *Coverage is a side-effect of design for testability.* The 0% is not an accident — it is the symptom of hard privates, top-level side effects, synchronous I/O, and a traversal that visits `loc` objects. Fix the seams (§2.4), not just the tests. Then the 40 unit + 10 integration + 8 E2E harness above will be **fast (<3 s), deterministic, and Windows-aware**, and will kill the mutants that currently survive unnoticed. Until then: **🔴 REJECT — do not merge.**

