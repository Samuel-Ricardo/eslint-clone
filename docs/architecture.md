# eslint-clone — Architecture Analysis

> **Solution Architect:** Wilson 🏗️ · Avanade Method C.O.D.E.  
> **Date:** 2026-08-29 · **Version:** 0.1.0 · **Status:** DRAFT — Awaiting Stakeholder Review  
> **Scope:** `C:\Users\Desktop\Desktop\Projects\js\vanilla\eslint-clone` — 3 source modules (238 LOC), 3 deps, Node 25.4.0  
> **Principle:** *Trade-offs explicit · Simplicity wins · Security by design*

---

## Table of Contents

1. [Executive Summary](#1-executive-summary)
2. [System Overview & Context](#2-system-overview--context)
3. [C4 Model](#3-c4-model)
4. [End-to-End Data Flow](#4-end-to-end-data-flow)
5. [Module Boundaries & Responsibilities](#5-module-boundaries--responsibilities)
6. [Architectural Styles, Patterns & Violations](#6-architectural-styles-patterns--violations)
7. [Dependency Analysis](#7-dependency-analysis)
8. [Component Deep Dive](#8-component-deep-dive)
9. [Quality Attributes (ISO 25010)](#9-quality-attributes-iso-25010)
10. [Security & Operational Posture](#10-security--operational-posture)
11. [Bugs, Debt & Risk Register](#11-bugs-debt--risk-register)
12. [Comparison to Real ESLint](#12-comparison-to-real-eslint)
13. [ADRs — Decision Log](#13-adrs--decision-log)
14. [Roadmap to Production-Grade Linter](#14-roadmap-to-production-grade-linter)
15. [Appendices](#15-appendices)

---

## 1. Executive Summary

**What it is:** A pedagogical, single-file-at-a-time **linter + auto-fixer** for two synthetic rules — `single-quote` (double→single) and `prefer-const/let` over `var` — implemented in ~238 LOC of vanilla ESM JavaScript.

**What it is NOT:** Not an ESLint replacement. No rule registry, no config cascade, no parser abstraction, no fix-vs-report separation, no test harness, no CI.

**Architectural verdict:**

| Dimension | Rating | Rationale |
|-----------|--------|-----------|
| **Cohesion** | 🔴 Low | `SyntaxTreeProcessor` mixes 3 concerns: traversal engine + rule logic + mutation (fixer). `Reporter` mixes formatting + codegen + I/O. |
| **Coupling** | 🔴 Tight | CLI (`index.js`) directly couples to `fs`, `espree`, `astring` concrete impls. No ports/adapters. |
| **Complexity** | 🟡 Low but brittle | Recursive DFS traversal O(n) is simple; custom state machine for `var`→`let`/`const` inference is fragile & undocumented. |
| **Extensibility** | 🔴 None | Adding a rule requires editing private methods + hook map. No plugin contract. |
| **Testability** | 🔴 0% | No tests, no DI, private fields (`#`) prevent isolated unit testing without reflection. |
| **Operability** | 🔴 Minimal | No error handling for parse errors, missing files, EACCES, or invalid JS. Process crashes raw. |

**Single biggest risk:** **Global AST mutation + silent bug** (`variableDeclaration` hook casing) means `src/syntaxTreeProcessor.js:113` never fires, so `var` declarations are never registered → `tobeReassigned` inference never triggers → `error.linted.js` output is identical to input yet the tool reports “fixed”. This is a **correctness debt with false-positive UX**.

**Recommendation:** STOP feature work. Fix P0 bugs, introduce Rule interface + Visitor abstraction, split Fixer from Linter, add baseline test harness before any rule expansion.

---

## 2. System Overview & Context

### 2.1 Business Intent

Reproduce a *tangible subset* of ESLint’s value prop (static analysis + autofix) for learning purposes, with minimal dependencies.

User journey: `developer → CLI → file path → console report + .linted.js artifact`.

### 2.2 C4 Level 1 — System Context

```mermaid
%% C4 Context — eslint-clone as black box
flowchart TB
    Dev([Developer<br/>Persona: JS learner])
    CLI[eslint-clone CLI<br/>Node.js ESM Binary]
    FS[(File System<br/>target/*.js)]
    NPM[(NPM Registry<br/>espree, astring, chalk)]

    Dev -- "npx eslint-clone -f target/error.js<br/>or npm run lint" --> CLI
    CLI -- "readFileSync<br/>writeFileSync .linted.js" --> FS
    CLI -- "parse<br/>generate" --> NPM
    CLI -- "chalk colored<br/>stderr/stdout" --> Dev

    style CLI fill:#1168bd,stroke:#0b4884,color:#fff
    style FS fill:#999,stroke:#666,color:#fff
```

**External actors & systems:**

- **Developer**: invokes via `node src/index.js --file <path>` or `eslint-clone` bin.
- **File System**: source of truth for code asset; also sink for fixed artifact.
- **NPM deps**: `espree` (parser), `astring` (codegen), `chalk` (terminal styling).

No network, no DB, no Azure service, no config file — *intentionally stateless CLI tool*.

### 2.3 Constraints & Assumptions

- Node ≥18 for `node:util parseArgs`.
- Single file per invocation; no glob, no `.eslintignore`.
- ECMAScript 2024, `sourceType: module`.
- Output always `${basename}.linted.js` in `process.cwd()` — overrides silently.

---

## 3. C4 Model

### 3.1 L2 — Container Diagram

Single **Node.js process container** (no micro-services). Three logical containers collapsed into one OS process:

```mermaid
flowchart TB
    subgraph Host["Node.js 25.4.0 Process (Single Thread)"]
        direction TB
        Entrypoint["src/index.js<br/>52 LOC — Orchestrator<br/>parseArgs, fs I/O, espree"]
        Processor["src/syntaxTreeProcessor.js<br/>147 LOC — Core Domain<br/>Traverse + Rules + Mutate"]
        Reporter["src/reporter.js<br/>39 LOC — Presentation + Codegen<br/>Sort, chalk, astring, write"]
    end

    FS[(File System)]
    Console([Console<br/>stderr/stdout])

    Entrypoint -- "ast: Program Node" --> Processor
    Processor -- "errors: Array<{message,errorLocation}><br/>mutated ast (by reference)" --> Entrypoint
    Entrypoint -- "{errors, ast, outputPath}" --> Reporter
    Reporter -- "fs.writeFileSync" --> FS
    Reporter -- "console.error/log" --> Console
    Entrypoint -- "fs.readFileSync" --> FS

    style Entrypoint fill:#438dd5,color:#fff
    style Processor fill:#85bbf0,color:#000
    style Reporter fill:#85bbf0,color:#000
```

**Container responsibilities:**

| Container | In | Out | State | Failure Domain |
|-----------|----|-----|-------|----------------|
| `index.js` | CLI args `string` | AST `object` | stateless | arg parse, file read, parse crash |
| `SyntaxTreeProcessor` | AST reference | `errors[]` | holds `#variables Map`, `#errors Map` | traversal recursion depth, mutation side-effects |
| `Reporter` | `errors[]`, `ast`, `outputPath` | side-effects (write + log) | stateless (static method) | write permission, codegen error |

### 3.2 L3 — Component Diagram (Static Structure)

```mermaid
classDiagram
    class Index {
        <<entrypoint>>
        +getFilePathFromCLI() string
        -filePath: string
        -outputFilePath: string
        -code: string
        -ast: Program
    }
    class SyntaxTreeProcessor {
        -#filePath: string
        -#errors: Map~string, Error~
        -#variables: Map~string, VarMeta~
        -#messages: object
        -#stages: {declaration, expressionDeclaration}
        -#variableKinds: {const, let, var}
        +constructor(filePath)
        +process(ast): Error[]
        -#storeError()
        -#handleLiteral()
        -#handleVariableDeclaration()
        -#handleExpressionStatement()
        -#traverse(node)
        -#checkDeclarationsThatNeverChanged()
    }
    class Reporter {
        <<static>>
        +report({errors, ast, outputPath}) void
        -sort(): errors
        -format(): chalk
        -generate(): astring
        -write(): fs
    }
    class Espree {
        <<external>>
        +parse(code, opts): AST
    }
    class Astring {
        <<external>>
        +generate(ast): string
    }
    class Chalk {
        <<external>>
        +red()/green()/gray()/yellow()
    }

    Index --> Espree : uses
    Index --> SyntaxTreeProcessor : instantiates
    Index --> Reporter : delegates
    Reporter --> Astring : uses
    Reporter --> Chalk : uses
    SyntaxTreeProcessor --> Chalk : indirect via error messages
    Index --> Chalk : BUG missing import
```

### 3.3 L4 — Code / Class Internals — Variable State Machine

The core “rule” is actually a **2-stage state machine** hidden inside `SyntaxTreeProcessor`:

```mermaid
stateDiagram-v2
    [*] --> declaration : #handleVariableDeclaration<br/>var x = ...<br/>store {kind,var, stage=declaration}
    declaration --> expressionDeclaration : MemberExpression<br/>x.name = ...<br/>heuristic: never reassigned object mutation → prefer const
    declaration --> expressionDeclaration : AssignmentExpression x = ...<br/>if already let → stay<br/>else → mutate to let + report
    expressionDeclaration --> expressionDeclaration : subsequent assignments<br/>idempotent (early return if let)
    declaration --> [*] : #checkDeclarationsThatNeverChanged<br/>if stage==declaration & kind!=const<br/>→ mutate to const + report
    expressionDeclaration --> [*]
```

**Takeaway:** Logic entangles *detection* (should be `const`?) with *mutation* (`node.kind = 'const'`). No `fix` object, no `context.report()`, no separation — **fix is side-effect during lint**.

---

## 4. End-to-End Data Flow

### 4.1 Flowchart (Happy Path + Failure Branches)

```mermaid
flowchart TD
    A([Start: node src/index.js -f target/error.js]) --> B{parseArgs<br/>node:util}
    B -- "--file missing" --> B1[console.error chalk.red<br/>process.exit 1<br/>BUG: chalk not imported → ReferenceError]
    B -- "file present" --> C[fs.readFileSync filePath utf8]
    C -- "ENOENT / EACCES" --> C1[Uncaught throw<br/>process crash<br/>no graceful handling]
    C -- "code string" --> D[espree.parse code<br/>ecmaVersion 2024 loc true]
    D -- "SyntaxError" --> D1[Uncaught throw<br/>crash, no reporter]
    D -- "ast: Program" --> E[SyntaxTreeProcessor#traverse ast<br/>DFS recursive]
    E --> F[#handleLiteral<br/>check raw includes double quote → storeError]
    E --> G[#handleVariableDeclaration<br/>BUG: hook key 'variableDeclaration' lowercase<br/>→ never invoked → #variables empty]
    E --> H[#handleExpressionStatement<br/>infer const/let via #variables<br/>→ mutates node.kind]
    H --> I[#checkDeclarationsThatNeverChanged<br/>remaining declaration → const]
    I --> J[process returns errors[]<br/>ast mutated by reference]
    J --> K[Reporter.report<br/>sort errors → console.error chalk<br/>astring.generate ast → fs.writeFileSync .linted.js]
    K --> L[[End: linted file + console summary]]
    style B1 fill:#f55,color:#fff
    style C1 fill:#f55,color:#fff
    style D1 fill:#f55,color:#fff
    style G fill:#fa0,color:#000
```

### 4.2 Sequence Diagram (Call Order)

```mermaid
sequenceDiagram
    autonumber
    actor Dev as Developer
    participant CLI as src/index.js
    participant FS as node:fs
    participant ESP as espree
    participant STP as SyntaxTreeProcessor
    participant REP as Reporter
    participant AST as astring
    participant CON as console

    Dev->>CLI: node src/index.js --file target/error.js
    CLI->>CLI: parseArgs() → filePath
    CLI->>FS: readFileSync(filePath)
    FS-->>CLI: code: string
    CLI->>ESP: parse(code, {ecmaVersion:2024, loc:true})
    ESP-->>CLI: ast: Program
    CLI->>STP: new SyntaxTreeProcessor(filePath)
    CLI->>STP: process(ast)
    loop DFS traverse every node key
        STP->>STP: hooks[node.type]?.(node)
        Note over STP: Literal → #handleLiteral<br/>variableDeclaration → SHOULD fire but doesn't<br/>ExpressionStatement → #handleExpressionStatement
    end
    STP->>STP: #checkDeclarationsThatNeverChanged()
    STP-->>CLI: errors: Array
    Note over CLI,STP: ast mutated IN PLACE (shared ref)
    CLI->>REP: report({errors, ast, outputFilePath})
    REP->>REP: errors.sort(by line:col)
    loop errors
        REP->>CON: console.error(chalk.red + gray loc)
    end
    REP->>AST: generate(ast)
    AST-->>REP: updatedCode: string
    REP->>FS: writeFileSync(outputFilePath, updatedCode)
    REP->>CON: console.log summary (green/red)
    REP->>CON: console.log fixed path (yellow)
```

**Key observation:** `ast` is passed by reference; `process()` both **returns diagnostics** and **mutates** the structure. This dual channel is implicit, undocumented, and violates Command-Query Separation.

---

## 5. Module Boundaries & Responsibilities

| Module | LOC | Public API | Responsibility (Intended) | Responsibility (Actual) | Cohesion |
|--------|-----|------------|---------------------------|-------------------------|----------|
| `src/index.js` | 52 | none (side-effect script) | CLI adapter, orchestration | CLI parsing + path calc + fs I/O + parse + wiring | Low — orchestrator does I/O + parsing + wiring + error handling |
| `src/syntaxTreeProcessor.js` | 147 | `process(ast): Error[]` | AST analysis + rule evaluation | Traversal engine + 2 rule impls + auto-fix mutation + error store | Very Low — 4 concerns in 1 class |
| `src/reporter.js` | 39 | `static report(opts)` | Presentation of results | Sorting + formatting + codegen + file write + console I/O | Low — reporter is also “fixer” + “writer” |

**Boundary violations:**

- **Fixer bleed:** Mutation happens in `SyntaxTreeProcessor` (domain) but codegen/writing lives in `Reporter` (presentation). No `Fixer` boundary.
- **Parser bleed:** `index.js` hard-codes `espree` options; `SyntaxTreeProcessor` assumes `loc` exists and `raw` exists (espree-specific). Swapping parser requires touching 2 modules.
- **Shared mutable state:** `ast` is a global mutable bag passed through all layers without cloning or freezing.

**Desired boundaries (target architecture):**

```
CLI Adapter → Linter Core (Parser Port → AST) → Rule Engine (Rule[] → Diagnostics) → Fixer (Diagnostics → Fixed AST) → Formatter (Diagnostics → String) → Writer (String → FS)
```

Currently: `CLI → Parser concrete → Traversal+Rules+Fixer → Formatter+Writer+Codegen` (collapsed).

---

## 6. Architectural Styles, Patterns & Violations

### 6.1 Styles Present

| Style | Evidence | Intentional? |
|-------|----------|--------------|
| **Imperative Script** | `index.js` top-level execution, no `main()` function, side-effects on import | Yes — simple CLI script style |
| **Visitor-like (hand-rolled)** | `hooks` map in `#traverse` + recursive `for..in` walk | Partial — mimics Visitor but broken |
| **Domain Model (Entity)** | `SyntaxTreeProcessor` as stateful entity holding `#variables`, `#errors` | Yes — but anemic + God object |

### 6.2 Patterns — Intended vs Actual

| Pattern | Expected ESLint Equivalent | Clone Implementation | Gap |
|---------|---------------------------|----------------------|-----|
| **Parser Adapter** | `Linter.defineParser()` | Hard-coded `espree.parse` in `index.js` | No abstraction; options scattered |
| **Rule** | `context.report()` with `meta.fixable` | `#handleLiteral` + `#handleExpressionStatement` private methods, direct `storeError` + `node.kind=` | No `Rule` interface, no `create()` factory, no severity |
| **Visitor** | `eslint/traverse` + `RuleTester` selective listeners | `hooks` object keyed by `node.type` (case-sensitive bug) | Incomplete; traverses *every* object key, not just AST child nodes → visits `loc`, `range`, etc. |
| **Reporter/Formatter** | Formatters (`stylish`, `json`) pluggable | `Reporter.report` static, hard-coded `chalk` + `console.error` | No formatter port |
| **Fixer** | `fixer.replaceText()` → pending fixes applied transactionally | Direct `node.kind = 'const'` mutation | No transactional fix, no `fix` range, no idempotency guard |

### 6.3 Coupling & Cohesion Metrics (Qualitative)

- **Afferent coupling (Ca):** `SyntaxTreeProcessor` Ca=1 (only `index.js`), `Reporter` Ca=1 — low reuse.
- **Efferent coupling (Ce):** `index.js` Ce=4 (`fs`, `path`, `espree`, `chalk` missing), `Reporter` Ce=3 (`astring`, `chalk`, `fs`) — high for LOC.
- **Instability I = Ce/(Ca+Ce):** `index.js` 0.8 (unstable), `STP` 0.2 but internally tightly coupled to AST shape.
- **Cohesion (LCOM):** `STP` LCOM high — 5 private methods operate on disjoint fields (`#handleLiteral` uses `#errors` only; `#handleVariableDeclaration` uses `#variables` only; `#handleExpressionStatement` uses both). Indicates class should be split.

### 6.4 SOLID Violations

- **S — Single Responsibility:** `STP` has ≥3 reasons to change (traversal, rule logic, fix strategy). `Reporter` has 2 (format, persist).
- **O — Open/Closed:** Adding a rule requires *opening* `STP` for modification (edit `#traverse` hooks + add handler).
- **D — Dependency Inversion:** High-level `index.js` depends on low-level `espree`, `fs` concretes, not on abstractions.

---

## 7. Dependency Analysis

### 7.1 Package Deps (from `package.json`)

| Dep | Ver | Purpose | Size | Alternatives | Trade-off |
|-----|-----|---------|------|--------------|-----------|
| `espree` | 10.0.1 | JS parser → ESTree AST, loc, raw | 28k cjs | `acorn` (lighter, faster), `@babel/parser` (heavy, supports JSX/TS), `meriyah` | **ADR-001** |
| `astring` | 1.8.6 | ESTree → codegen | minimal | `escodegen` (legacy), `@babel/generator`, `recast` (preserves formatting) | **ADR-002** |
| `chalk` | 5.3.0 | Terminal colors | ESM-only 5.x | `picocolors` (tiny), `kleur`, no dep (ANSI manually) | **ADR-003** |

### 7.2 Dependency Graph (npm)

```
eslint-clone@1.0.0
├─ astring@1.8.6
├─ chalk@5.3.0
└─ espree@10.0.1
   ├─ acorn@8.11.3  (espree wraps acorn)
   ├─ acorn-jsx@5.3.2
   └─ eslint-visitor-keys@3.4.3
```

Depth = 2, no dedup issues, but introduces **implicit transitive coupling** to `acorn` anyway.

### 7.3 Why `Map` vs `Array`? (ADR-004)

- `#errors: Map<locationString, Error>` dedupes by location. But `locationString = "file:line:col"` as Map key **loses multiple errors per location** (last wins). Array would preserve all. Current choice trades correctness for dedup.
- `#variables: Map<name, meta>` keyed by identifier name — **fails for shadowed scopes** (e.g., `var x` in function + global `x` collide). Real ESLint uses scope manager (`eslint-scope`).

### 7.4 Node Built-ins

- `node:util parseArgs` — modern, no dep, but forces Node ≥18. Alternative `yargs`/`commander` would add help, validation, subcommands.
- `node:path`, `node:fs` sync APIs — simple but **blocking** the event loop; acceptable for single-file CLI but non-scalable for linting thousands of files (would need async + worker).

---

## 8. Component Deep Dive

### 8.1 `src/index.js` — Entrypoint & Orchestrator (52 LOC)

```js
// responsibilities mixed:
getFilePathFromCLI() // parseArgs + validation + error exit
path.join(process.cwd(), `${basename(file, ".js")}.linted.js`) // output path calc
fs.readFileSync // I/O
espree.parse // parse
new SyntaxTreeProcessor(filePath).process(ast) // analysis
Reporter.report({errors, ast, output}) // presentation + write
```

**Issues:**

- **Missing `import chalk`** — `chalk.red(...)` in catch block throws `ReferenceError: chalk is not defined`, masking the original error. P0.
- **Path handling bug:** `path.basename(filePath, ".js")` only strips `.js` suffix if `filePath` ends exactly with `.js`; `foo.jsx` → `foo.jsx.linted.js` double extension; absolute vs relative leaves `process.cwd()` join questionable for absolute inputs.
- **Sync I/O:** Blocks; no try/catch around `readFileSync` or `espree.parse` — any error crashes without reporter.
- **No `main()` guard:** Code executes on import, preventing unit testing / library reuse.

### 8.2 `src/syntaxTreeProcessor.js` — God Class (147 LOC)

**State:** `#filePath`, `#errors`, `#variables`, `#messages`, `#stages`, `#variableKinds`

**API:** `process(ast) → Error[]` — but also mutates `ast`.

**Method breakdown:**

| Method | Cyclomatic | Does | Hidden Coupling |
|--------|------------|------|-----------------|
| `#storeError` | 1 | builds location string, Map.set | assumes `loc.start.{line,column}` exists |
| `#handleLiteral` | 3 | if raw && isString && includes `"` → report | reads `node.raw` (espree-specific; acorn raw differs) |
| `#handleVariableDeclaration` | 1 | for each declarator → `#variables.set(name, {originalKind, stage, node})` | **stores reference to shared `nodeDeclaration` object** — all declarators of `var a,b` share same `node` ref → mutating one mutates all |
| `#handleExpressionStatement` | ~6 | complex branching: MemberExpression → const, else let | relies on `#variables` being populated (fails if hook bug prevents it) |
| `#traverse` | recursion | hooks dispatch + `for..in` over all keys | visits non-node objects (`loc`, `range`), deep recursion risk (stack overflow on huge file) |
| `#checkDeclarationsThatNeverChanged` | 2 | filter `stage===declaration` → const | mutates `node.kind` again |

**Critical bug — Hook casing:**

```js
hooks = {
  Literal: ...,
  variableDeclaration: ..., // BUG: ESTree type is "VariableDeclaration" (capital V)
  ExpressionStatement: ...,
}
hooks[node.type]?.(node) // never matches VariableDeclaration nodes
```

Result: `#variables` stays empty → `#handleExpressionStatement` early-returns on `!has(varName)` → `#checkDeclarationsThatNeverChanged` iterates empty → **no `var` → `const`/`let` fixes**. Demonstrated by `error.linted.js` still containing `var text = "Hello World"` (see §11).

**Shared reference bug:**

```js
// var a = 1, b = 2; → single nodeDeclaration object
for (let d of node.declarations) this.#variables.set(d.id.name, {nodeDeclaration})
// later: nodeDeclaration.kind = 'const' affects both a and b
```

Works coincidentally but semantically incorrect for `var a = 1, b; b = 2` scenarios.

### 8.3 `src/reporter.js` — Presentation + Side Effects (39 LOC)

```js
static report({errors, ast, outputFilePath}) {
  errors.sort(...).forEach(log)
  const updated = astring.generate(ast) // BUG: astring drops comments, raw quotes → double quotes regenerated
  fs.writeFileSync(output, updated)
  console.log(summary)
}
```

**Issues:**

- **Sort comparator uses string compare for line/col:** `aLine !== bLine` where `aLine` is string from `split(":").slice(1)` — `"10" !== "2"` true, but `"10" - "2" = 8` numeric coercion later hides bug; however `"2" !== "10"` string inequality vs numeric sort mismatch for lexicographic edge.
- **Codegen lossy:** `astring` regenerates from AST, not from source; comments (`// text = "123"`) stripped? Verified: `error.linted.js` output lost the 4 commented lines — data loss.
- **Quote regression:** Even if `single-quote` errors are reported, **no fix is applied to `raw`** — `astring` always regenerates with double quotes (default). So fixer is inconsistent: `var`→`const` mutates kind, but quotes not mutated.
- **Synchronous write + no error handling:** `writeFileSync` may throw `EACCES`, unhandled.
- **Hard-coded `chalk` + `console`:** Untestable without monkey-patching `console`.

---

## 9. Quality Attributes (ISO 25010)

| Attribute | Status | Evidence | Target SLAs (if prod) |
|-----------|--------|----------|----------------------|
| **Functional Suitability** | 🔴 40% | 1 of 2 rule families broken; quote rule report-only, var rule dead due bug | 100% rule pass rate, idempotent fix |
| **Performance** | 🟡 OK for n=1 file | DFS recursion O(n) nodes; `for..in` visits extra keys → ~2× waste | <100ms per file, <500MB heap for 10k LOC |
| **Compatibility** | 🟡 ESM only | `type:module`, `chalk@5` ESM-only → breaks CJS consumers | Dual ESM/CJS |
| **Usability** | 🔴 Poor | No `--help`, no `--fix` flag, output path magic, crashes raw | `eslint --help` parity |
| **Reliability** | 🔴 Crash-prone | Unhandled `readFileSync`, `espree.parse`, `writeFileSync`, missing `chalk` import | Graceful exit codes 0/1/2 |
| **Security** | 🟡 Low risk surface | No input sanitization for `filePath` (path traversal `../../etc/passwd` read) — low severity as local CLI, but could be exploited if wrapped as service | Validate path inside `cwd` |
| **Maintainability** | 🔴 Low | God class, no tests, no types, private fields, stringly-typed stages | Add TS, Rule interface |
| **Portability** | 🟢 High | Pure JS, Node 25.4.0, no native addons | Node 18+ CI matrix |

---

## 10. Security & Operational Posture

### 10.1 Threat Model (STRIDE-lite for CLI)

| Threat | Applicable? | Mitigation Now | Needed |
|--------|-------------|----------------|--------|
| **Spoofing** | No | — | — |
| **Tampering** | ⚠️ | `fs.writeFileSync` overwrites `.linted.js` without backup, no checksum | Add `--dry-run`, atomic write (tmp+rename) |
| **Repudiation** | No | CLI logs to stdout/stderr only | Add `--format json` for audit |
| **Info Disclosure** | ⚠️ | `filePath` absolute path leaked in `errorLocation`; stack traces on crash reveal internals | Redact paths with `path.relative(cwd)` |
| **DoS** | ⚠️ | Recursive `#traverse` unbounded; malicious JS with deep nesting (10k depth) → stack overflow → crash | Iterative traversal or depth limit |
| **Elevation** | ⚠️ | No validation of `filePath`; if exposed as service (e.g., VSCode extension) could read arbitrary FS | Allowlist `cwd` + normalize |

### 10.2 Operational Gaps

- **Exit codes:** Always 0 unless `process.exit(1)` on missing arg; lint errors still exit 0 → CI cannot fail pipeline. Real ESLint: exit 1 if errors.
- **No logging levels:** `console.error` vs `console.log` mixed; no `--quiet`.
- **No CI:** No GitHub Actions, no `npm test`, `test` script is `exit 1` placeholder.

---

## 11. Bugs, Debt & Risk Register

### 11.1 P0 — Must Fix Before Any Demo

| # | Title | File:Line | Symptom | Root Cause | Impact | Fix |
|---|-------|-----------|---------|------------|--------|-----|
| **B01** | Missing `chalk` import in `index.js` | `src/index.js:2-6` vs `20` | `ReferenceError: chalk is not defined` when `--file` missing, masks UX | Import omitted | 100% crash on error path | Add `import chalk from "chalk"` |
| **B02** | Hook case mismatch `variableDeclaration` | `src/syntaxTreeProcessor.js:113` | `var`→`const`/`let` never fires; `error.linted.js` identical to input; false “fixed” message | Lowercase vs ESTree `VariableDeclaration` | Core feature broken | Rename to `VariableDeclaration` |
| **B03** | `astring` quote regression | `reporter.js:21` | Single-quote rule reports but never fixes; generated code uses double quotes | No `raw` mutation; `astring` defaults to `"` | Fix inconsistency | Mutate `literal.raw = "'"+value+"'"` or switch to `recast`/`escodegen` with `format.quotes="single"` |

### 11.2 P1 — High Debt

| # | Title | Location | Impact | Effort |
|---|-------|----------|--------|--------|
| **D01** | Recursive `for..in` visits non-AST keys (`loc`, `raw`) | `#traverse:119` | Wasted cycles + potential infinite loop if `node[key]` circular | 1d — Use `eslint-visitor-keys` or explicit `childKeys` list |
| **D02** | Sort comparator string vs numeric | `reporter.js:6-11` | Latent lexicographic mis-sort for line 10 vs 2 | 1h — `Number(aLine)` |
| **D03** | `Map` key `location` loses multi-errors per line | `#storeError:25` | Last error wins per location | 2h — Use `Array` + dedup flag |
| **D04** | Shared `nodeDeclaration` ref across declarators | `#handleVariableDeclaration:42` | Coupled mutation | 4h — Store per-declarator node or clone |
| **D05** | `path.basename(..., ".js")` double extension | `index.js:29` | `foo.jsx.linted.js` nonsense | 1h — Use `path.parse` |
| **D06** | Sync I/O blocks event loop | `index.js:32`, `reporter.js:22` | Non-scalable for multi-file | 1d — Async `fs/promises` + `Promise.all` |
| **D07** | No parser error handling | `index.js:33-37` | Crash on syntax error | 2h — try/catch → `Reporter` |
| **D08** | Comments stripped by `astring` | `reporter.js:21` | Data loss (see `target/error.js` 4 comment lines missing) | 1d — Preserve comments via `espree` `comment:true` + `astring` `comments:true` or use `recast` |

### 11.3 Evidence — `error.linted.js` vs Expected

**Input `target/error.js` (435 bytes, 22 LOC):**
```js
var text = "Hello World" + "! :D";
var neverAssigned = {};
neverAssigned.name = "Samuel Ricardo";
var tobeReassigned = {};
tobeReassigned = { name: "ana" };
...
```

**Actual `error.linted.js` (337 bytes, 12 LOC collapsed):**
```js
var text = "Hello World" + "! :D"; // ← still var, still double
var neverAssigned = {};              // ← should be const (never reassigned? actually member assign → const heuristic)
var tobeReassigned = {};             // ← should be let (reassigned 2×)
let result = ...
```

**Expected if bugs fixed:**
```js
const text = 'Hello World' + '! :D'; // var→const (never reassigned) + quotes
const neverAssigned = {}; 
neverAssigned.name = 'Samuel Ricardo';
let tobeReassigned = {};
...
```

---

## 12. Comparison to Real ESLint

| Dimension | Real ESLint (v9) | `eslint-clone` Clone | Gap |
|-----------|------------------|----------------------|-----|
| **Parser** | `espree` default + `parser` option (acorn, babel, TS) pluggable | Hard-coded `espree@10` `ecmaVersion:2024` | No parser abstraction; cannot handle JSX/TS |
| **AST & Scope** | `eslint-scope` for scope analysis, `estraverse`+`visitor-keys` | Hand-rolled DFS `for..in` | No scope; `var` shadowing broken |
| **Rule Model** | `Rule` object `{meta, create(context)}` → returns visitor `{"VariableDeclaration": fn}`; severity `off/warn/error`; `context.report({node, message, fix})` | Private `#handle*` methods, direct `Map` + mutation | No rule contract, no severity, no isolability |
| **Fixer** | `SourceCodeFixer` transactional: collects `fix` edits (range→text), applies sorted, conflict-free, `verifyAndFix()` loop | Direct `node.kind = "const"` mutation, no ranges | No atomicity, no `--fix` flag, no idempotency |
| **Config** | Cascading `eslint.config.js` / `flat config`, `overrides`, `extends`, `plugins` | None | Zero extensibility |
| **Reporter/Formatters** | Pluggable formatters (`stylish`, `json`, `junit`) | Hard-coded `chalk` + `console` | No machine-readable output |
| **CLI** | `eslint . --fix --ext .js,.ts -c .eslintrc` glob, ignore, cache | `node src/index.js --file <path>` single file | No glob, no ignore, no cache |
| **Processors** | `--fix` loop, `linter.verifyAndFix()` up to 10 passes | Single pass, no loop | Incomplete fix for chained edits |
| **Testing** | `RuleTester` harness, 10k+ tests | `npm test` → `exit 1` placeholder | No proof |
| **Architecture** | Hexagonal: `Linter` core ↔ `SourceCode` ↔ `Rule` ↔ `Fixer` ↔ `CLI` | Monolithic script; core = CLI | Cannot embed as lib |
| **Distribution** | `eslint` bin + `api` (`Linter` class) for programmatic use | `bin: eslint-clone -> src/index.js` only, no lib export | Not consumable as API |

**Mermaid: Real ESLint vs Clone Layering**

```mermaid
flowchart LR
    subgraph Real["Real ESLint Layered"]
        direction TB
        RCli[CLI — yargs, glob, cache]
        RCore[Linter Core — verify, SourceCode]
        RScope[Scope Manager]
        RRules[Rule Registry — 200+ rules]
        RFix[SourceCodeFixer — transactional]
        RForm[Formatters — stylish/json]
        RPar[Parser Adapter — espree/babel]
    end
    subgraph Clone["Clone Monolith"]
        direction TB
        CCli[src/index.js — parseArgs + fs + espree]
        CProc[SyntaxTreeProcessor — traverse+rules+fix]
        CRep[Reporter — format+astring+write]
    end
    Real .- gap 100 LOC vs 20k+ -.-> Clone
    style Real fill:#094,stroke:#063,color:#fff
    style Clone fill:#a33,stroke:#600,color:#fff
```

---

## 13. ADRs — Decision Log

> Full ADRs in `docs/adr/*.md` (ADR-001..007). Summaries below; each ADR documents **Context → Decision → Consequences → Trade-offs → Alternatives**.

| ADR | Title | Status | Decision | Consequence |
|-----|-------|--------|----------|-------------|
| **ADR-001** | Parser Choice: `espree` | Accepted → Review | `espree 10.0.1` hard-coded, `ecmaVersion:2024`, `loc:true` | Simple, ESLint-compatible ESTree, but no JSX/TS, tied to `raw`/`loc` shape |
| **ADR-002** | Code Generation: `astring` | Accepted → Re-evaluate | `astring.generate(ast)` lossy regen | Minimal dep, but strips comments & normalizes quotes; consider `recast` |
| **ADR-003** | Terminal Styling: `chalk` | Accepted | `chalk 5.3.0` ESM-only | Nice UX, forces ESM, broken import in `index.js` |
| **ADR-004** | State Stores: `Map` vs `Array` | Accepted → Amend | `Map` keyed by `location`/`name` | Dedup but loses multi-errors & shadows |
| **ADR-005** | Traversal: Hand-rolled DFS vs Visitor lib | Accepted (implicit) | Recursive `for..in` + `hooks` map | Zero dep, but visits non-nodes, case bug, stack risk |
| **ADR-006** | No Config / Plugin System | Accepted (scope cut) | No `.eslintrc`, no `Rule` interface | Simplicity for demo, but zero extensibility |
| **ADR-007** | ESM (`type:module`) & Node 25 | Accepted | ESM `import`, `node:util parseArgs`, `chalk@5` | Modern, but breaks CJS, requires Node ≥18 |

**Key trade-off summary:**

```
Simplicity (3 deps, 238 LOC, no build)  ⟷  Correctness (bugs, no scope, no tests)
                                        ⟷  Extensibility (no Rule/Plugin)
                                        ⟷  Operability (sync I/O, no CI, crash on error)
```

---

## 14. Roadmap to Production-Grade Linter

### 14.1 Phase 0 — Stabilize (P0, 1–2 days)

- [ ] Fix B01 (`chalk` import), B02 (hook case), B03 (quote mutation or `astring` options).
- [ ] Add `try/catch` around `fs.readFileSync`, `espree.parse`, `fs.writeFileSync`; exit codes 0/1/2.
- [ ] Fix `Reporter.sort` numeric coercion, `path.parse` for output.
- [ ] Add `if (import.meta.url === `file://${process.argv[1]}`)` guard to prevent execution on import.

### 14.2 Phase 1 — Test & Quality Gate (3–5 days)

- [ ] `vitest` + `RuleTester` mini-harness; snapshot tests for `target/error.js → error.linted.js`.
- [ ] Add `eslint-visitor-keys` + iterative traversal; fix `Map` → `Array` for errors.
- [ ] CI: GitHub Actions `node 18,20,22,25` matrix, `npm ci`, `npm test`, `npm run lint`.

### 14.3 Phase 2 — Decouple Architecture (1–2 weeks)

```
CLI (yargs, glob) → Linter (verify(ast, rules)) → Rules (Rule[]) → Fixer (edits[]) → Formatter → Writer
```

- [ ] Define `Rule` contract: `interface Rule { meta:{fixable:string}, create(ctx:Context):Visitor }`.
- [ ] Split `SyntaxTreeProcessor` into `Traverser` + `SingleQuoteRule` + `PreferConstRule` + `ScopeManager`.
- [ ] Introduce `Fixer` collecting `{range, text}` edits, applied via `applyFixes(source, edits)`.
- [ ] Preserve comments via `espree` `comment:true` + `attachComment:true`.

### 14.4 Phase 3 — Extensibility (2–4 weeks)

- [ ] Flat config `eslint-clone.config.js` + `defineConfig`.
- [ ] Plugin loader (`plugins: ["prefer-const"]`), rule severity levels.
- [ ] Formatter ports (`--format json|stylish`), `--fix` vs `--fix-dry-run`.
- [ ] Performance: async `fs/promises`, worker for multi-file, cache.

### 14.5 Non-Functional Targets (NFRs)

| NFR | Target | Measurement |
|-----|--------|-------------|
| Lint latency p95 | <100ms per file (<1k LOC) | `vitest bench` |
| Fix idempotency | 2 passes converge | `verifyAndFix` loop test |
| Test coverage | ≥80% branches | `c8`/`v8` |
| No crash | 100% graceful exits on malformed JS | fuzz `espree.parse` errors |
| DX | `npx eslint-clone --help` works | manual |

---

## 15. Appendices

### A. LOC & Churn (git)

- **238 LOC** src: `index.js` 52 + `reporter.js` 39 + `syntaxTreeProcessor.js` 147.
- **16 commits** `main`, author Samuel Ricardo, MIT 2024, conventional `sparkles/gear` emojis, no PRs.

### B. Mermaid — Full Data-Flow with Error Paths

See §4.1 flowchart (includes `ENOENT`, `SyntaxError`, missing arg branches).

### C. Glossary

- **ESTree**: Standard for JS AST nodes (`Program`, `VariableDeclaration`, etc.).
- **Visitor**: Pattern where traversal dispatches `enter`/`exit` per node type.
- **Fixer**: Component that transforms AST/source without re-parsing.
- **Rule**: Self-contained diagnostic unit (e.g., `no-var`, `quotes`).

### D. Decision to STOP

Per Wilson protocol: **STOP — Await stakeholder review** before implementing roadmap §14. All ADRs filed in `docs/adr/` must be approved.

---

*Generated by Wilson — Solution Architect. Trade-offs explicit, decisions documented, simplicity respected.*

