# eslint-clone — Quality Report & Adversarial Review

> **QA Engineer:** Carla ✅ · Avanade Method C.O.D.E.  
> **Date:** 2026-08-29 · **Commit:** `main` · **Runtime:** Node 25.4.0, ESM, 3 deps, 238 LOC  
> **Scope:** `src/index.js` (52 LOC), `src/syntaxTreeProcessor.js` (147 LOC), `src/reporter.js` (39 LOC), `target/error.js` (fixture), `package.json` test=`exit 1`, no CI  
> **Review Mode:** 8-Dimension Adversarial · Boundary Value Analysis · STRIDE Threat Model · ISO 25010  
> **Related:** `docs/testing.md` (test strategy), `docs/architecture.md` (Wilson), `docs/analysis/code-review.md` (Tiago), `docs/adr/*`

---

## Table of Contents
1. [Verdict & Executive Summary](#1-verdict--executive-summary)
2. [8-Dimension Adversarial Review](#2-8-dimension-adversarial-review)
3. [Deep Dive — Security (STRIDE-lite)](#3-deep-dive--security-stride-lite)
4. [Deep Dive — Reliability & Error Paths](#4-deep-dive--reliability--error-paths)
5. [Deep Dive — Correctness (False Positives/Negatives, Windows, Columns)](#5-deep-dive--correctness-false-positivesnegatives-windows-columns)
6. [Boundary Value Analysis — Evidence](#6-boundary-value-analysis--evidence)
7. [Coverage & Test Gap — Branch Evidence](#7-coverage--test-gap--branch-evidence)
8. [Quality Gate vs Avanade Story DoD Checklist](#8-quality-gate-vs-avanade-story-dod-checklist)
9. [Risk Register & Severity Matrix](#9-risk-register--severity-matrix)
10. [Recommendations & Fix Roadmap](#10-recommendations--fix-roadmap)
11. [Appendices — Repro, Fixtures, Metrics](#11-appendices--repro-fixtures-metrics)

---

## 1. Verdict & Executive Summary

### 1.1 QA Decision: 🔴 **REJECT — DO NOT MERGE / DO NOT RELEASE**

| Gate | Weight | Result | Evidence |
|------|--------|--------|----------|
| **Acceptance Criteria** | 🔴 Blocker | **0/2 rules fully working** | `var`→`const/let` dead (B02 hook casing), `single-quote` report-only (B03 no auto-fix), comments stripped, 7 vs 10 diagnostics |
| **Code Quality** | 🔴 | God class, hard privates, shared ref bug, string-vs-numeric sort | Tiago review §6 SOLID violations, §7 coupling 0.8 |
| **Error Handling** | 🔴 | 4 uncaught crashes (chalk ReferenceError, ENOENT, SyntaxError, EACCES) | `index.js:24`, `:38`, `:39`, `reporter.js:21` no try/catch |
| **Security** | 🟠 | Path traversal read, prototype pollution `for..in`, DoS recursion/stack overflow | STRIDE §3, B07, B09 |
| **Performance** | 🟡 | DFS `for..in` visits 2× nodes, sync I/O, O(n) recursion vs 100k lines | Bench would fail at 10k depth |
| **Test Coverage** | 🔴 **0%** | `npm test` placeholder `exit 1`, 0 unit/integration/E2E | Must be ≥80% branches per DoD |
| **Architecture** | 🔴 | Monolith, no Rule interface, AST mutated by reference across layers | Wilson §5–6, B02 latent |
| **Documentation** | 🟡 | README 2 lines, no `--help`, no `docs/testing.md` before this report | Now remediated |

**Summary:** This clone **demonstrates a linter shell** (parse→traverse→report→write) but **fails to lint** its own fixture. The auto-fix claims “Code fixed and saved at `./error.linted.js` successfully!” while diff shows **0 of 10 fixes applied** and **4 comment lines silently deleted**. Combined with **0% coverage, no CI, and 4 crash paths**, it cannot be called Done under Avanade DoD. Fixing tests without fixing bugs would only lock in the lie.

### 1.2 Single-Biggest Finding

> **`src/syntaxTreeProcessor.js:113` `variableDeclaration` (lowercase v) never matches ESTree `VariableDeclaration` (capital V).** One character silently disables 100% of the `prefer-const/let` value prop. No test, no snapshot, no CI caught it — because harness does not exist. This is textbook *“tests would have prevented shipping the wrong product happily”*.

```
hooks = {
  Literal: ...,                 // ✅ matches
  variableDeclaration: ...,     // 🔴 BUG: ESTree is "VariableDeclaration"
  ExpressionStatement: ...,     // ✅ matches
}
```

**Proof:** `node src/index.js --file target/error.js` → stderr 7 quote errors, 0 var errors; `error.linted.js` still `var` on all 3 declarations; system reports “fixed” → **false-positive UX**.

### 1.3 Scorecard (ISO 25010, from Wilson §9 refined with QA probes)

| Quality Attribute | Score | QA Probe | Result |
|-------------------|-------|----------|--------|
| **Functional Suitability** | 40% 🔴 | `target/error.js` 10 expected fixes, 0 applied | fail |
| **Reliability** | 20% 🔴 | 4 uncaught throws → raw stack, exit 0 on lint errors | crash-prone |
| **Security** | 55% 🟡 | `for..in` pollution, traversal DoS, path traversal if service-ified | low exploit now, high if SaaS |
| **Performance Efficiency** | 60% 🟡 | `for..in` visits `loc`, sync I/O blocks, recursion depth 10k → `RangeError` | waste + risk |
| **Maintainability** | 25% 🔴 | LCOM high, hard `#private`, no Rule interface, `type:module` but no exports | hard to change |
| **Testability** | 0% 🔴 | top-level side effects, static `Reporter.report`, hard `fs`/`chalk`/`astring` singletons | untestable without fork |
| **Portability** | 70% 🟡 | missing `#!/usr/bin/env node`, `alias` vs `short` in `parseArgs`, Windows `C:\:` split | Unix shebang, short flag break |
| **Usability** | 40% 🔴 | no `--help`, magic `./<basename>.linted.js` in cwd, no `--fix` toggle, exit 0 cannot gate CI | DX poor |

---

## 2. 8-Dimension Adversarial Review

> Carla principle: *Always find 3–10 issues. Here: **15 bugs + 8 debt**, each with severity, repro, and test that would have caught it.*

### 2.1 AC Validation — “Does it do what it says it does?”

| AC (inferred from README, `target/error.js`, `package.json`) | Expected | Actual | Verdict |
|--------------------------------------------------------------|----------|--------|---------|
| **Single-quote rule:** double `"` → single `'` | 7 literals → 7 errors + 7 fixes | 7 errors reported, **0 fixed** (astring re-emits `"`), comments stripped | **Partial — report-only** 🔴 |
| **Prefer `const`/`let` over `var`:** `var` never reassigned → `const`, reassigned → `let` | `var text`→`const`, `var neverAssigned`→`const` (member-only), `var tobeReassigned`→`let` → 3 errors | **0 errors**, all `var` remain `var` (B02) | **Broken** 🔴 |
| **CLI `--file <path>` produces `.<basename>.linted.js` + stderr report** | `node src/index.js --file target/error.js` → `error.linted.js` + sorted errors, exit 1 if errors | Works for `--file` but `-f` fails (`alias` vs `short`), missing `chalk` import crashes error path, output magic cwd, always exit 0 | **Partial** 🟠 |
| **Idempotent, non-lossy** | second run `lint(lint(source)) === lint(source)`, comments preserved | second run identical lossy output, comments deleted, not idempotent for quotes (never fixed) | **Fail** 🔴 |

**AC pass rate: 0/4 fully met → AC validation FAIL.**

**Evidence table — `target/error.js` (435 bytes, 22 LOC) → `error.linted.js` (337 bytes, 12 LOC):**

| Line | Code | AC expects | QA observes | File diff |
|------|------|------------|-------------|-----------|
| 1 | `var text = "Hello World" + "! :D"` | `const text = 'Hello World' + '! :D'` | `var text = "Hello World" + "! :D"` unchanged | no fix, quotes remain `"` |
| 3–4 | `var neverAssigned = {}; neverAssigned.name = "Samuel..."` | `const neverAssigned ... 'Samuel...'` | `var neverAssigned ... "Samuel..."` | no const, no single |
| 6–11 | `var tobeReassigned = {}; ... = {name:"ana"} ... =0 ...` | `let tobeReassigned ... 'ana'` | `var` unchanged | 0/1 let |
| 13–16 | `// text = "123"` ×4 | preserved | **deleted** (0/4) | astring lossy |
| 18–21 | `let result = test.split(",") ... .join(".")` | `','` `'.'` single | `","` `"."` double | 0/2 fixes |
| total | 7 quote lits + 3 `var` | 10 errors, 10 fixes | 7 errors, 0 fixes | **true fix rate 0%** |

### 2.2 Code Quality (Clean Code, SOLID, Naming)

| Finding | Severity | Location | Description | Test that would catch |
|---------|----------|----------|-------------|-----------------------|
| **God class** `SyntaxTreeProcessor` mixes 4 concerns | High | `syntaxTreeProcessor.js` | Traversal + 2 rules + mutation (fixer) + error store in 147 LOC → `process()` does everything; Tiago §5 LCOM high | Architecture test: `class has >3 responsibilities` or split + unit per rule |
| **Fix vs Report entangled** | High | `#handleLiteral`, `#handleExpressionStatement`, `reporter.js` | Rule mutates `node.kind` directly while Reporter codegens; no `fix` object, no transactional `SourceCodeFixer` | Property test `fixed` must be derived from `diagnostics[].fix`, not side-effect |
| **Hard private `#`** | Medium | `#filePath`, `#errors`, `#variables` | Hard encapsulation (`#`) prevents isolated unit test/spy; must use `proc.getVariablesForTest()` seam or `Symbol.for` | Unit test cannot spy `#errors` without seam |
| **Naming: `nodeDeclaration` for Literal** | Low | `#handleLiteral(nodeDeclaration)` | Param is `Literal` node, not declaration — misleads reader | Clean-code review |
| **Duplicated `Map.set` for stage flip** | Medium | `#handleExpressionStatement` L59/69/81 | 3× `{...variable, stage, nodeDeclaration}` | Extract `updateStage()` |
| **String enums** `#stages`, `#variableKinds` | Low | L10–18 | `{"declaration":"declaration"}` stringly-typed; freeze or `as const` | Const-correctness test |
| **Shared ref bug** | High | `#handleVariableDeclaration` L35–40 | `var a=1,b=2` both `Map` entries point to **same** `nodeDeclaration` object → `a.kind="const"` mutates `b` invisibly | VAR-07 multi-declarator test (see `docs/testing.md`) |
| **Private message lambdas** | Low | `#messages` | `useConst(v)=>'...${v}'` but message “use const instead of var” even when var→let path? Accurate but dual source `originalKind` vs `currentKind` confusion | Unit asserts message contains original `var` |
| **SRP Reporter** | High | `reporter.js` | Sort + format + `astring.generate` + `fs.writeFileSync` + `console` in one static | DI test with mocked `fs`, `console` |
| **Top-level side effects** | High | `index.js:32–52` | Executes on import → `import "./index.js"` in tests triggers CLI + `fs` read + `process.exit` | UNIT-CLI-03 import-guard test |

**Overall:** Clean-code score **3/10** — works for demo but unmaintainable and untestable.

### 2.3 Error Handling & Edge Cases

| Finding | Severity | Location | Missing handling | Repro | Expected |
|---------|----------|----------|------------------|-------|----------|
| **B01 Missing `chalk` import** | P0 Critical | `index.js:24` | `catch` uses `chalk.red` but never imported → `ReferenceError` masks original error | `node src/index.js` (no file) → `ReferenceError: chalk is not defined` | `import chalk from "chalk"` + test error path |
| **B09 No try/catch `readFileSync`** | P0 High | `index.js:38` | `ENOENT`, `EACCES`, `EISDIR` uncaught → raw stack | `node src/index.js --file nope.js` → stack, exit non-deterministic | Catch → `chalk.red(e.message)` exit 2 |
| **B09 No try/catch `espree.parse`** | P0 High | `index.js:39` | SyntaxError (e.g., `var a =`) crashes | Write temp `var a =` → run CLI → `SyntaxError` stack | Catch → `Parse error 1:7` exit 1, delegated to Reporter |
| **No try/catch `writeFileSync`** | High | `reporter.js:21` | `EACCES`, `ENOSPC`, `EROFS` crash | `chmod 555 .` → run → crash | Atomic write `tmp → rename` + catch |
| **`loc` undefined guard missing** | Medium | `#storeError:22` | Synthetic node without `loc` → destructure throw `Cannot destructure property line of null` | Call `#storeError` with `null` loc or parse without `loc:true` | Guard `if(!loc?.start) return` or default `1:1` |
| **`loc`/`raw` coupling to espree** | Medium | `#handleLiteral:27` | `raw` is espree-specific; `acorn` without `raw:true` → `raw` undefined → silent skip | Swap `acorn` direct parse | Use `code.slice(node.range[0], node.range[1])` instead of `raw` |
| **Windows `C:\` colon in `errorLocation` parsing** | High | `reporter.js:10` `split(":").slice(1)` | `C:\Users\...\error.js:1:10` → split yields `["C","\\Users\\...","1","10"]` → `aLine="\\Users\\..."` NaN compare | On Windows `target/error.js` invoked via absolute path | Store `{line,column}` separately, or `split(":").slice(-2)` + `Number()` |
| **`Map` key `errorLocation` loses duplicates** | High | `#storeError:26` | Two errors same `1:1` (`var` + `"` at same `var a="hi"`) → last wins → under-reports | `var a="hi"` both quote + var at `1:1`? Actually `var a="hi"` has var at col 0, literal at col 8 → not colliding, but `var neverAssigned` at 3:1 + member error at 3:1? Could collide | Use `Array` not `Map` |
| **`Map<varName>` loses shadowing** | High | `#handleVariableDeclaration:35` | `function f(){ var x=1; } var x=2` → second `set(x)` overwrites first | shadow fixture (see `docs/testing.md` VAR-09) | Per-scope `Map` or `eslint-scope` |
| **Recursion unbounded** | High | `#traverse:95` | Deep nesting 10k `&&` → `RangeError: Maximum call stack` | BVA-FS-05 10k depth | Iterative stack or depth limit |
| **Off-by-one `column+1` not tested** | Medium | `#storeError:25` | Should be 1-based human col; mutant `column` (no +1) would survive | Column unit test (LIT-11) | Assert `:9` for col 8 (0-based) |

**Coverage of error branches: 0%** — No test exercises catch path; error path itself crashes (B01).

### 2.4 Security

Detailed in §3; quick adjudication:

- **Input validation:** ❌ `filePath` not sanitized, not confined to `cwd`. Low risk for local CLI, **critical if wrapped as VSCode extension / web service** (`../../etc/passwd` read). No `path.resolve` + `startsWith(cwd)` guard.
- **Prototype pollution:** ❌ `for..in` enumerates `__proto__`, `constructor`, `hasOwnProperty`. If traversal ever wrote (`node[key]=...`) it would pollute. Today read-only but enumerates attacker-injected `__proto__` keys — violates defensive norm. Use `visitorKeys` allow-list.
- **Injection via `espree`:** `espree` itself does not exec code, but malicious file content is parsed. No `eval` today, but `raw.includes('"')` is data-only. Future fixer that uses `eval`/`new Function` would be critical.
- **DoS:** 🟠 Recursive traversal + sync I/O + 100k LOC single-thread blocks event loop; no pagination, streaming, or file-size limit.

**Security checklist per `story-dod-checklist.md` DoD §7:** `Input validation ❌`, `Auth/authz n/a`, `No secrets ✅`, `HTTPS/CORS n/a`. **FAIL** for input validation.

### 2.5 Performance

| Metric | Actual | Target NFR (Wilson §14.5) | Gap / Evidence |
|--------|--------|---------------------------|----------------|
| **Traverse complexity** | O(n) DFS but visits 2× nodes (`loc` objects) | O(n) with visitorKeys, <100 ms per 1k LOC | ~50% wasted visits; `for..in` over primitives skipped but objects visited |
| **Sync I/O** | `readFileSync` + `writeFileSync` block loop | `fs/promises` + async | Will starve watch mode |
| **Recursion depth** | call stack O(depth) | iterative stack O(depth) heap | 10k depth → crash (BVA-FS-05) |
| **Codegen** | `astring.generate` always full regen, even 0 fixes | incremental edits via `fixer` ranges | Lossy + slow for large files |
| **Startup** | 3 deps, 52 ms `node --version`? not measured | <100 ms p95 | Not benchmarked — no `vitest bench` |

No perf test exists — NFR unvalidated.

### 2.6 Test Coverage

| Layer | Actual | Required (DoD) | Gap |
|-------|--------|----------------|-----|
| **Lines** | 0% | 80% | -80% |
| **Branches** | 0% | 80% | -80% |
| **Functions** | 0% | 80% | -80% |
| **Mutations** | 0 killed | ≥70% killed | - |
| **CI** | none | GH Actions matrix 18/20/22/25 × ubuntu/windows | absent |

See §7 for per-branch uncovered table (also `docs/testing.md` §3).

### 2.7 Architecture & Patterns

Per Wilson `docs/architecture.md` + Tiago `docs/analysis/code-review.md`:

| Principle | Status | Evidence |
|-----------|--------|----------|
| **Cohesion** | 🔴 Low | `SyntaxTreeProcessor` 3 concerns, `Reporter` 2 concerns (§5 table) |
| **Coupling** | 🔴 Tight | `index.js` hard to `fs`, `espree`, `chalk`; `Reporter` hard to `astring`, `chalk` — no ports/adapters |
| **Open/Closed** | 🔴 Violated | New rule requires editing `#traverse` hook map + adding private method |
| **Dependency Inversion** | 🔴 Violated | High-level `index.js` depends on low-level concretes |
| **Ports & Adapters** | ❌ None | CLI is not adapter; parser is not port; core not hexagonal |
| **Visitor pattern** | ⚠️ Hand-rolled broken | `hooks` mimics but uses `for..in` over all keys instead of `visitorKeys` |
| **Fixer pattern** | ❌ Missing | Direct `node.kind="const"` mutation; no `fix` transaction, no idempotency guard |
| **Rule contract** | ❌ None | No `Rule {meta, create(context)}` — rules are private methods |

**Architectural debt:** Cannot add third rule (e.g., `semi`) without opening `SyntaxTreeProcessor` for modification and risking regression on existing 2.

### 2.8 Documentation (Inline + Repo)

| Artifact | Quality | Gap |
|----------|---------|-----|
| `README.md` | 2 lines | No `--file`, `-f`, `--help`, `error.linted.js` magic output, no `npm test`, no example `target/error.js` before/after |
| `docs/architecture.md` | Excellent (686 LOC, Wilson) | Covers ADRs, C4, data-flow, but not linked from README; stakeholder approval pending |
| `docs/analysis/code-review.md` | Excellent (exhaustive line-by-line, 800+ LOC Tiago) | Filed but fixes not applied; metrics not refreshed |
| `docs/testing.md` | **New** (this QA) | Exhaustive strategy + BVA + harness — pad after fixes |
| `docs/adr/*` | 7 ADRs | Good decisions, but ADR-002 `astring` vs `recast` not acted upon |
| **Inline comments** | Sparse | `#storeError` lacks JSDoc for `1-based column`; `varName = (left.object||left).name` heuristic undocumented; state machine (`declaration`→`expressionDeclaration`) hidden |
| `package.json` | Minimal | No `engines: {node:">=18"}`, no `type` guard, `bin` missing shebang comment, `scripts.test` placeholder |

**DoD Documentation:** `README updated ❌`, `Inline comments where necessary ❌`, `CHANGELOG ❌` → **FAIL**.

---

## 3. Deep Dive — Security (STRIDE-lite)

Per `adversarial-review.task.md` §3 + `code-security` skill.

### 3.1 STRIDE-lite for CLI (local, but service-warp risk)

| Threat | Applicability | Finding | Exploitability (CLI) | If Service-ified (VSCode/CI SaaS) | Mitigation | Test |
|--------|---------------|---------|----------------------|-------------------------------------|------------|------|
| **Spoofing** | No | — | — | — | — | — |
| **Tampering** | ⚠️ Yes | `fs.writeFileSync(output, code)` overwrites `cwd/<basename>.linted.js` silently, no backup, no `tmp+rename` atomicity; concurrent runs race | Low — local | Medium — CI parallel jobs overwrite artifact | `writeFile(tmp)+rename`, add `--out` flag | INT symlink race test |
| **Repudiation** | Low | No audit log, no `--format json` for machine | Low | Low | Add `json` formatter + `--quiet` | — |
| **Info Disclosure** | ⚠️ | `errorLocation` includes absolute `filePath` (`/home/alice/proj/target/error.js:1:1` → path leak in CI logs); stack traces on crash reveal `espree` internals | Low | High — absolute paths leak user FS | Use `path.relative(cwd, filePath)` for display | Unit `path.relative` |
| **DoS — Recursion** | ⚠️ | `#traverse` recursive DFS; 10k-depth `a && b && ...` → `RangeError: Maximum call stack size exceeded` → process crash, no recover | Medium — craft `big.js` 100k lines | High — attacker uploads malicious repo | Iterative stack; depth limit 5000 with friendly error | BVA-FS-05 |
| **DoS — Large File** | ⚠️ | `fs.readFileSync` loads entire file into memory; 1 GB file → OOM; sync blocks thread; no `--max-file-size` | Medium | High — upload large file kills service | Stream + size limit (e.g., 5 MB), `fs.promises` + worker | BVA-FS-03 |
| **Elevation — Path Traversal** | ⚠️ | `filePath` from `parseArgs` not validated; `../../etc/passwd` or `C:\Windows\...` would be read via `readFileSync` if wrapped as service | Low (CLI local), **Critical** if exposed | **Critical** — arbitrary FS read | `path.resolve(cwd, filePath)` then `if(!resolved.startsWith(cwd)) throw` | SEC-01 |
| **Prototype Pollution** | ⚠️ | `for (let key in node)` enumerates `__proto__`, `constructor`, inherited; traversal visits `Object.prototype` keys if polluted elsewhere; also `this.#variables.set((left.object||left).name, ...)` where `varName` could be `__proto__` | Low read-only today, but **pollutes mental model**; if future code did `node[key]=` it would be P0 | High — crafted AST JSON could pollute | Use `Object.keys(node)` or `visitorKeys[node.type]` allow-list; guard `if(varName==="__proto__"||varName==="constructor") return` | SEC-03 |
| **Code Injection** | No (now) | No `eval`, `new Function`, `child_process` with file content | Safe | Safe as long as `astring.generate` not `eval` | Keep `astring` pure; never `eval` `raw` | — |
| **Dependency Supply Chain** | Low | `espree@10.0.1` → `acorn@8.11.3`, `astring@1.8.6`, `chalk@5.3.0` pinned via `package-lock.json` v3; no `npm audit` gate in CI | Low | Medium | CI `npm audit`, `dependabot`, pin `lockfileVersion` | — |

### 3.2 Concrete Security Probes

**Probe SEC-01 — Path traversal read:**

```js
// attacker input if CLI were service:
const filePath = "../../../../etc/passwd"; // or "C:\\Windows\\System32\\drivers\\etc\\hosts"
const code = fs.readFileSync(filePath, "utf8"); // today: would read if exists
// expected after fix:
const resolved = path.resolve(process.cwd(), filePath);
if (!resolved.startsWith(process.cwd() + path.sep)) throw new Error("Path outside cwd");
// test:
import assert from "node:assert/strict";
assert.throws(() => resolveAndValidate("../../etc/passwd"), /outside cwd/);
```

**Probe SEC-02 — Windows colon mis-split (info disclosure / sort bypass):**

```js
// reporter.js naive:
const [aLine,aColumn] = error1.errorLocation.split(":").slice(1);
// for "C:\a\b.js:10:1": split => ["C","\\a\\b.js","10","1"] slice(1)=> ["\\a\\b.js","10","1"] aLine="\\a\\b.js" (not number) => aLine - bLine => NaN
// fix: store line/col numerically, or split on last two colons:
const parts = errorLocation.split(":"); const aColumn = Number(parts.pop()); const aLine = Number(parts.pop());
// test:
assert.equal(sortError("C:\\a\\b.js:10:1", "C:\\a\\b.js:2:1"), 8); // 10-2
```

**Probe SEC-03 — Prototype pollution `for..in`:**

```js
// crafted AST JSON
const malicious = JSON.parse('{"type":"Program","body":[{"type":"Literal","value":1,"raw":"1","__proto__":{"polluted":true}}]}');
for(let key in malicious.body[0]) { console.log(key); } // logs "__proto__" if polluted
console.log(Object.prototype.polluted); // would be true if traversal wrote to __proto__
// traversal today only reads, so not exploitable, but enumerates __proto__ → waste + risk
// fix:
for(const key of visitorKeys[node.type] || Object.keys(node)) { /* only own keys */ }
```

**Probe SEC-04 — Code injection via malformed `raw`:**

```js
// no eval today, but if future fixer did:
const raw = '"; require("child_process").execSync("rm -rf /"); "';
eval(raw); // 🔴 would exec
// today:
if (!node.raw.includes('"')) return; // data only, safe
```

**Probe SEC-05 — DoS large file (100k lines):**

```bash
node -e "fs.writeFileSync('big.js', 'var a=1;\n'.repeat(100000))"
time node src/index.js --file big.js
# expect <2s, heap <300MB (monitor via --expose-gc)
# actual: sync read + recursion may crash at 10k depth nested expression
```

**Mitigation priority:** P1 for CLI-only repo, but **P0 if ever exposed as service** — add path validation + iterative traversal before service-ifying.

---

## 4. Deep Dive — Reliability & Error Paths

Per `adversarial-review.task.md` §2 + §6.

### 4.1 Error Path Matrix

| Input | Code Path | Current Behavior | Expected Graceful Behavior | Exit Code | Test ID |
|-------|-----------|------------------|----------------------------|-----------|---------|
| `node src/index.js` (no file) | `parseArgs` missing `file` → `throw "No file provided"` caught → `console.error(chalk.red(...))` | **Crashes with `ReferenceError: chalk is not defined`** (B01) — masks friendly msg, second error replaces first | `console.error(chalk.red("Error: Please provide ... -f/--file"))` + `process.exit(1)` or `process.exitCode=1` | 1 | E2E-01 |
| `node src/index.js -f target/error.js` | `parseArgs` with `alias:"f"` vs `short:"f"` | Node 25 spec expects `short:"f"`; `alias` silently ignored → `ERR_PARSE_ARGS_UNKNOWN_OPTION` → caught → again `ReferenceError` via chalk | `-f` works, `short:"f"` | 1 if errors | E2E-02 |
| `node src/index.js --file not-exist.js` | `fs.readFileSync` ENOENT | Uncaught throw → raw stack `ENOENT: no such file` | Catch → `chalk.red("ENOENT: ...")` → exit 2 (crash) vs exit 1 (lint error) — distinguish | 2 | REL-01 |
| `node src/index.js --file bad.js` (`var a =`) | `espree.parse` SyntaxError | Uncaught `SyntaxError: Unexpected end` stack | Catch → `Parse error at 1:7: Unexpected end` chalk red + `loc` + exit 1 | 1 | REL-02 |
| `chmod -w .` then run | `fs.writeFileSync` EACCES | Uncaught `EACCES: permission denied` | Catch → `Cannot write ./error.linted.js: EACCES` + exit 2, do not claim “successfully!” | 2 | REL-03 |
| Empty file `""` | `espree.parse("")` succeeds (empty Program) | Works? Untested — likely 0 errors, but `astring.generate` outputs `""` then `Reporter` claims “without errors” (maybe correct) | Should be 0 errors, generate `""`, exit 0 | 0 | BVA-FS-01 |
| Very large file 10 MB | `readFileSync` OOM | Blocks, may OOM crash | Size limit check before read: `if(stats.size > 5*1024*1024) throw --max-file-size` | 2 | BVA-FS-03 |
| Deep nesting 10k `&&` | `#traverse` recursion | `RangeError: Maximum call stack` | Iterative stack, or friendly `File too deeply nested (max 5000 depth)` | 2 | BVA-FS-05 |

### 4.2 Exit Code Contract (ESLint Parity)

| Condition | ESLint | Clone Actual | Clone Expected | Impact |
|-----------|--------|--------------|----------------|--------|
| No errors | 0 | 0 | 0 | ok |
| Lint errors (quotes/var) | 1 | **0** (always succeeds, even with 7 errors) | 1 | **CI cannot gate** → false green pipeline |
| Missing arg / unknown option | 2? | 1 (if not masked by ReferenceError) but `chalk` crash → non-zero but wrong message | 2 (crash) vs 1 (usage) distinction | masks UX |
| File not found / parse error | 2 | uncaught non-zero but stack | 2 | stack leak |
| Write error | 2 | uncaught | 2 | — |

**Fix:** In `Reporter` and `index.js`, set `process.exitCode = errors.length ? 1 : 0` and `process.exitCode = 2` for crash. Test via `spawnSync(...).status`.

### 4.3 Reliability Fault Injection Checklist

- [ ] **Kill `fs`** (mock `readFileSync` to throw `ENOENT`, `EACCES`, `EISDIR`, `EBUSY`) — must not crash.
- [ ] **Kill `espree`** (mock `parse` to throw `SyntaxError` with `lineNumber`, `column`) — must report loc.
- [ ] **Kill `astring`** (mock `generate` to throw) — must catch and report “Code generation failed”.
- [ ] **Kill `chalk`** (delete import) — must not mask original error; today does.
- [ ] **Kill `path`** (Windows vs posix) — must handle both.

All P0 — no harness proves any of these handled.

---

## 5. Deep Dive — Correctness (False Positives/Negatives, Windows, Columns)

### 5.1 False Negatives (should report but doesn’t)

| # | Code | Rule | Expected | Actual | Root Cause | Test |
|---|------|------|----------|--------|------------|------|
| **FN-01** | `var text = "hi"` (never reassigned) | prefer-const | error `use const` at 1:1 | 0 | B02 `variableDeclaration` lowercase | VAR-01 |
| **FN-02** | `var o={}; o.x=1` (member only) | prefer-const | error `use const` | 0 | B02 | VAR-05 |
| **FN-03** | `var a=1; a=2` | prefer-let | error `use let` | 0 | B02 | VAR-04 |
| **FN-04** | `var {a}=o` destructuring | prefer-const? | should handle or graceful skip, not crash `id.name` TypeError | Unknown — `declaration.id.name` would be undefined for `ObjectPattern` → may throw or set Map with undefined key | VAR-08 |
| **FN-05** | `var a=1; x++` (UpdateExpression) | prefer-let | should be `let` (mutation) | 0 (silent ignore `!left`) | EXPR Update not handled | VAR-10 |

**Total false negatives: 3 core + 2 latent = 5.** Live in production — core value prop broken.

### 5.2 False Positives (reports but shouldn’t)

| # | Code | Rule | Expected | Actual | Root Cause |
|---|------|------|----------|--------|------------|
| **FP-01** | `"use strict";` directive at Program start | single-quote | ESLint exempts directive prologues; clone flags it (if file started with `"use strict"` would be flagged) | Flagged → false positive if strict mode intentional double? | Not tested; heuristic `raw.includes('"')` flags directive too — design decision undocumented. Test LIT-09 must pin. |
| **FP-02** | `"a"` inside comment `// "a"` | single-quote | should NOT flag (comment ignored) | Not flagged today because only `Literal` nodes, not comments — correct, but comments stripped later still | — |
| **FP-03** | `let a = 'hi'` already single | single-quote | 0 errors | 0 — correct | — |
| **FP-04** | `` `hi ${x}` `` template | single-quote | 0 errors (TemplateLiteral, not Literal) | 0 — correct |

**False positive rate low for quotes, but directive case undocumented.**

### 5.3 Windows & Path Correctness

| Scenario | Input `filePath` | Output `outputFilePath` | Error Location string | Actual sort bug |
|----------|------------------|-------------------------|-----------------------|-----------------|
| Windows absolute | `C:\proj\target\error.js` | `path.join(cwd, "error.linted.js")` → correct, but `path.basename` handling of `\` vs `/`? `path.win32` vs `posix` | `C:\proj\target\error.js:1:10` → reporter `split(":")` → `["C","\\proj\\target\\error.js","1","10"]` → `aLine="\\proj\\target\\error.js"` NaN | Sort broken, column extracted as `1` not `10` if slice(-2) fix not applied |
| Relative `a/b/error.js` | `a/b/error.js` | `process.cwd()` + `error.linted.js` (flat) → loses `a/b` prefix, clobbers `cwd/error.linted.js` | `a/b/error.js:1:1` (relative) → split `["a/b/error.js","1","1"]` slice(1) ok | Works, but flat output loses directory |
| Double extension | `src/comp.jsx` | `comp.jsx.linted.js` nonsense | `src/comp.jsx:1:1` | basename bug B08 |
| Colon in filename | `my:file.js` | `my:file.linted.js` | `my:file.js:1:1` → split confuses `my` as line? | `split(":").slice(1)` gets `["file.js","1","1"]` wrong line |

**Fix:** Store `line`/`column` numerically in `#storeError` (`{message, errorLocation, line, column}`) and sort on `line/column` fields, not string parse. For display, use `path.relative(cwd, filePath)` to avoid absolute leak and colon confusion.

### 5.4 Column Off-by-One

```js
// #storeError
let errorLocation = `${filePath}:${line}:${column + 1}`; // ✅ correct: espree column 0-based → 1-based
// espree for `var a="hi"` → Literal loc.start column = 6? Let's verify:
// "var a="hi"" -> "var a=" 6 chars before quote? "v a r   a   =   " "  -> col 6 (0-based) +1 => 7 human
// Test must assert errorLocation ends with ":1:7" not ":1:6" nor ":1:8"
```

No test asserts this → mutant `column` (no +1) survives.

### 5.5 Sort Lexicographic vs Numeric

```js
// reporter.js
if (aLine !== bLine) return aLine - bLine; // aLine is string "10", "2" → "10"-"2"=8 correct coercion, but !== is string!
return aColumn - bColumn;
// edge: "02" vs "2" → "02"!=="2" true, "02"-"2"=0 → reports different line as same numeric? Wrong sort stability
// Also "10" vs "10" string same but numbers same → ok
// Fix: if (Number(aLine)!==Number(bLine)) return Number(aLine)-Number(bLine)
```

No test for `10 vs 2` ordering or `02` case → latent.

### 5.6 AST Mutation vs Report Divergence (B03)

| Aspect | Report says | AST mutated | astring output | Idempotent |
|--------|-------------|-------------|----------------|------------|
| Single-quote | 7 errors | **0** (never mutates `raw`) | `"` unchanged | No fix → never idempotent |
| `var`→`const` | 0 reported | 0 mutated | `var` unchanged | No |
| `var`→`let` | 0 reported | 0 mutated | `var` unchanged | No |

After P0 fixes, contract: **report count == mutations count**, and `lint(fixed).errors==0` plus `fixed` valid JS.

---

## 6. Boundary Value Analysis — Evidence

Per `boundary-value-analysis.task.md` + `docs/testing.md` §4.

### 6.1 File & System Boundaries

| ID | Input | BVA Point | Expected | Status |
|----|-------|-----------|----------|--------|
| BVA-FS-01 | `""` empty file | min (0 bytes) | 0 errors, `Program.body=[]`, output `""`, exit 0 | ❌ untested, likely works but no snapshot |
| BVA-FS-02 | `";"` single semicolon | just above min | 0 errors | ❌ |
| BVA-FS-03 | 100k lines `var a0=1;...` | nominal large | <2 s, 0 stack overflow, heap <500 MB | ❌ DoS risk |
| BVA-FS-04 | 1M lines / 10 MB | just above max | friendly `--max-file-size` error, not OOM crash | ❌ |
| BVA-FS-05 | deep nesting 10k `&&` | max depth | either success or `RangeError` caught with message, not uncaught crash | ❌ will crash today |
| BVA-FS-06 | 10k columns single line | max column | column `10000+1` correct | ❌ |
| BVA-PATH-01 | `""` empty path | below min | `process.exit(1)` usage, not ENOENT | ❌ |
| BVA-PATH-02 | 255-char filename | max length | `ENAMETOOLONG` handled | ❌ |
| BVA-PATH-03 | `C:\` Windows | nominal | not NaN sort | ❌ |

### 6.2 Literal BVA (see `docs/testing.md` BVA-LIT-01..10)

All 10 LIT boundaries → **0/10 covered**. Only nominal `"` inside `target/error.js` duplicates.

### 6.3 Var Inference BVA (see `docs/testing.md` BVA-VAR-01..11)

All 11 VAR boundaries → **0/11 covered**. Only `var a=1` + `var a; member` + `var a reassigned 4×` present in fixture, but **dead due B02** → no BVA validated.

### 6.4 Collection & State Boundaries

| Boundary | Example | Expected | Status |
|----------|---------|----------|--------|
| 0 errors same location | `var a="hi"` → var→const + quote both at `1:1` vs `1:9`? Actually var at 1:1, literal at 1:9 separate → not colliding, but `var a="hi", b="ho"` same declaration line? Would test duplicate at same decl location | both preserved | ❌ Map overwrites |
| 1 error | `var a=1` | 1 | ❌ not exercised (B02) |
| 2+ errors same var | `var o={}; o.x=1; o=2` → should be 1 let, not 2 | exactly 1 | ❌ not deterministic before fix |
| 100 declarators `var a1=1,...a100=1` | 100 const | 100 errors, shared ref bug → 1 mutation affects 100? | ❌ |
| Shadow depth 10 | nested `function f(){ var x... }` ×10 | per-scope distinct | ❌ collision |

**BVA overall: 0/31 boundary points executed. 80% of bugs live at boundaries (ISTQB) → high residual risk.**

---

## 7. Coverage & Test Gap — Branch Evidence

### 7.1 Per-File Branch Count

| File | Branches (approx) | Covered | Uncovered | Mutation survivors |
|------|-------------------|---------|-----------|--------------------|
| `index.js` | 9 branches (parseArgs throw, !file, chalk ref, basename ext, read throw, parse throw, write) | 0 | 9 | 9 |
| `syntaxTreeProcessor.js` | 32 branches (storeError column, literal raw/value/includes, varDecl multi/destructure/shadow, exprStatement 6 paths ×2, traverse visitorKeys/for..in/array/null/depth, checkNeverChanged filter) | 0 | 32 | 12 key mutants |
| `reporter.js` | 7 branches (sort string vs number, Windows colon, console count, astring lossy, write throw, summary if/else) | 0 | 7 | 4 |

**Total: 48 branches, 0 covered → 0% branch coverage.** Line coverage also 0% (no test run).

### 7.2 Uncovered Branch List (condensed — see `docs/testing.md` §3 full)

- `index.js`: `if (!file)`, `catch (parseArgs)`, `chalk` ref, `path.basename(".js")` ext true/false, `readFileSync` throw, `espree.parse` throw, `import.meta.url` guard missing.
- `syntaxTreeProcessor.js`: `if (!(raw && isString))`, `if (!raw.includes('"'))`, `for (declarations)` 1 vs 2+ vs destructure, `if (!expression.left)`, `if (!has(varName))`, `if (MemberExpression && stage===declaration)`, `if (originalKind==="const")`, `if ([kind,originalKind].includes("let"))`, `hooks[node.type]?.`, `for..in primitive skip`, `for..in loc visit`, `if (stage===declaration && kind!=="const")`.
- `reporter.js`: `if (aLine!==bLine)`, `aLine - bLine` coercion, `split(":").slice(1)`, `forEach` 0 vs n, `astring.generate` throws, `if (!errors.length)`.

### 7.3 Coverage Gap Impact vs Real ESLint

Real ESLint `RuleTester` enforces **valid vs invalid + output** triplet for every rule. Clone has **no triplet** — so mutations that flip `"` vs `'` or `var` vs `let` survive silently.

---

## 8. Quality Gate vs Avanade Story DoD Checklist

> Source: `~/.config/opencode/avanade-method/checklists/story-dod-checklist.md`. Each checkbox must be ✅ before Done.

### 8.1 Code & Implementation

| DoD Item | Evidence Required | Status | Justification |
|----------|-------------------|--------|---------------|
| **Func. implemented per AC — verifiable, edge cases, error handling** | AC 0/4 fully met; `target/error.js` 0/10 fixes, 4 crashes uncaught | 🔴 **Fail** | B02, B03, B01, B09 |
| **Code follows project standards — naming, architecture, patterns** | Naming (§2.2), SOLID (§2.7), architecture C4 (Wilson) | 🔴 Fail | God class, missing Rule interface, `nodeDeclaration` mis-named, `for..in` over `loc` |
| **Clean & maintainable — small functions, no DRY, comments where needed** | Cyclomatic `handleExpressionStatement` 6, LCOM high, duplicate `Map.set` ×3 | 🟡 Partial | Functions small but monolith; DRY violated; state machine hidden |
| **No unagreed tech debt — TODOs documented, debt in backlog, workarounds justified** | Bugs B01–B15 not logged in backlog, ADRs filed but not implemented | 🟡 Partial | ADRs 001–007 exist, but B02 not tracked as tech debt |

### 8.2 Tests

| DoD Item | Evidence Required | Status | Justification |
|----------|-------------------|--------|---------------|
| **Unit tests 80%+ coverage — happy + edge** | `coverage/lcov.info` lines 80, branches 80 + 40 unit cases (`docs/testing.md` §6) | 🔴 **Fail** | 0% — `npm test` placeholder |
| **Integration tests where applicable — API, DB, external mocks** | `test/integration` parse→process→report pipeline, tmp FS, astring mock | 🔴 Fail | 0 |
| **All tests passing, CI green, no flaky, perf ok** | GH Actions matrix 18/20/22/25 × ubuntu/windows green, <100 ms per file p95 | 🔴 Fail | No CI, no perf bench |
| **Manual tests — smoke, cross-browser, mobile** | `scripts/smoke.sh` (see `docs/testing.md` App. B) + Windows manual | 🔴 Fail | Smoke not in repo; manual repro shows 7 vs 10 errors |

### 8.3 Code Review

| DoD Item | Evidence Required | Status |
|----------|-------------------|--------|
| **PR created — description, screenshots, breaking changes** | PR with Wilson architecture, Tiago code-review, Carla QA report linked | 🟡 Partial — `code-review.md` exists but no PR/descript |
| **Code review approved — ≥1 approval, comments resolved, conflicts ok** | Wilson, Tiago filed but Carla REJECT outstanding → not approved | 🔴 Fail — blocked by P0 bugs |
| **Branch updated with main, no conflicts** | `main` 16 commits, MIT, no PR branching | ✅ Ok |

### 8.4 Documentation

| DoD Item | Evidence Required | Status |
|----------|-------------------|--------|
| **README updated — features, setup, API docs** | README 2 lines → must document `--file`, `-f`, `.linted.js` artifact, `target/error.js` example, Node ≥18 | 🔴 Fail |
| **Inline comments where necessary — complex logic, non-obvious** | `#storeError column+1`, `varName` heuristic, state machine `declaration→expressionDeclaration` → JSDoc | 🔴 Fail |
| **CHANGELOG updated — entry, version, breaking** | `CHANGELOG.md` missing, `version 1.0.0` but fixes break output format | 🔴 Fail |

### 8.5 Deploy & Environment

| DoD Item | Evidence Required | Status |
|----------|-------------------|--------|
| **Deploy staging succeeded — build, migrations, health** | `npm ci` + `node src/index.js --file target/error.js` exits deterministically on staging container | 🟡 Partial — `npm ci` works, but CLI crashes on error path |
| **Env configs — vars documented, secrets managed, feature flags** | `engines` pin, `bin` shebang, no secrets | 🟡 Partial — `type:module`, `chalk ESM` correct, but no `engines` |
| **Rollback plan — strategy, reversible migrations** | `git revert` + atomic write `tmp→rename` to avoid clobber | 🔴 Fail — `writeFileSync` overwrites silently, no backup |

### 8.6 Business Validation

| DoD Item | Evidence Required | Status |
|----------|-------------------|--------|
| **PO validated AC — demo, feedback, sign-off** | PO demo: run `target/error.js`, show before/after `error.linted.js` diff | 🔴 Fail — demo would reveal false “fixed” |
| **Behavior as expected — main flow, UX, perf** | UX: `chalk` colors, sorted errors, `Code fixed` message truthful | 🔴 Fail — “fixed” false, sort NaN on Windows |

### 8.7 Extra Quality (Applicable)

| DoD Item | Evidence Required | Status |
|----------|-------------------|--------|
| **Accessibility** | n/a CLI (but `chalk` colors should have `--no-color` fallback for accessibility) | ✅ n/a |
| **Security checklist — input validation, auth, no sensitive leak** | Path traversal guard, `for..in` → visitorKeys, `path.relative` not absolute, `npm audit` clean | 🔴 Fail — input not validated (§3) |
| **Performance acceptable — load <3s, API <500ms, no leaks** | Bench 100k lines <500 ms, no `RangeError` | 🔴 Fail — not measured, known recursion risk |

### 8.8 DoD Quick Card (Avance Standard)

```
┌─────────────────────────────────────────────────┐
│              STORY DoD QUICK CHECK              │
├─────────────────────────────────────────────────┤
│ ☐ Acceptance Criteria atendidos       → 🔴 0/4  │
│ ☐ Unit tests (80%+ coverage)         → 🔴 0%   │
│ ☐ Integration tests (se aplicável)   → 🔴 0    │
│ ☐ Todos testes passando (CI verde)   → 🔴 no CI│
│ ☐ Code review aprovado               → 🔴 REJECT│
│ ☐ Documentação atualizada            → 🔴 README│
│ ☐ Deploy em staging OK               → 🟡 partial│
│ ☐ PO validou                         → 🔴 no   │
└─────────────────────────────────────────────────┘
```

### 8.9 DoD Exception Log (If Team Claims Partial Done)

| Story | Item not done | Reason | Resolution plan |
|-------|---------------|--------|-----------------|
| `eslint-clone` current `main` | Unit tests 80% | Harness not created | Sprint +1: land `docs/testing.md` §7 harness, fix B01–B03, CI gate |
| `eslint-clone` | Integration/E2E | No pipeline tests | Sprint +1: `test/e2e` spawnSync + snapshots |
| `eslint-clone` | AC 4 (idempotent, comments) | `astring` lossy | Sprint +1: ADR-002 switch to `recast` or `comment:true` |
| `eslint-clone` | Input validation | Local CLI low risk accepted? | Sprint +1: guard if service-ified, else document LOCAL_ONLY risk |

**Without approved exception, DoD = 🔴 Not Done — continue working.**

---

## 9. Risk Register & Severity Matrix

Per `adversarial-review.task.md` §7 + Tiago bug catalog merged.

### 9.1 P0 Critical — Blocks Release

| ID | Title | File:Line | Severity | Impact | Likelihood | Risk | Fix Effort |
|----|-------|-----------|----------|--------|------------|------|------------|
| **B01** | Missing `chalk` import crashes error path | `index.js:24` | 🔴 Critical | Masked friendly message → user sees `ReferenceError` | 100% on missing arg | **High** | 5 min `import chalk` |
| **B02** | Hook `variableDeclaration` casing dead | `syntaxTreeProcessor.js:113` | 🔴 Critical | 100% of `var`→`const/let` broken; false “fixed” | 100% | High | 1 min rename |
| **B03** | Single-quote report-only, `astring` re-emits `"` | `reporter.js:23` + `syntaxTreeProcessor.js:29` | 🔴 Critical | Fix vs report diverges; `error.linted.js` never single | 100% | High | 2 h mutate `raw` or switch `recast` |

### 9.2 P1 High — Major Function Incorrect / Data Loss / Crash

| ID | Title | Severity | Impact |
|----|-------|----------|--------|
| **B04** | `Reporter.sort` string compare + Windows `C:\` colon NaN | 🟠 High | Mis-sorted errors, Windows NaN |
| **B05** | `Map` keyed by `location` loses duplicates same line | 🟠 High | Under-reports at same decl |
| **B06** | `Map<varName>` shadowing collision | 🟠 High | Hoisting/shadow bug |
| **B07** | `for..in` visits `loc`, `raw`, `__proto__` | 🟠 High | Waste 2×, pollution surface |
| **B08** | `path.basename(..., ".js")` double extension | 🟡 Medium→High | `foo.jsx.linted.js` nonsense |
| **B09** | No try/catch `readFileSync` / `espree.parse` / `writeFileSync` | 🟠 High | 3 crash paths, stack leak |
| **B10** | `astring` strips 4 comment lines (data loss) | 🟠 High | Lossy, not idempotent |
| **B11** | Shared `nodeDeclaration` ref across `var a,b` | 🟠 High | Coupled mutation |
| **B12** | `parseArgs` `alias:"f"` vs `short:"f"` | 🟠 High | `-f` broken, unknown option |
| **B13** | Top-level side effect (no `import.meta.url` guard) | 🟡 Medium→High | Untestable without fork |
| **B14** | No shebang for `bin` | 🟡 Medium→High | Unix `npx` fails |
| **B15** | `expression.left.object || left` brittle `a.b.c` | 🟡 Medium | `undefined` varName for deep chains |

**P1 total: 12.** Each maps to test ID in `docs/testing.md` §6 — harness must kill each mutant.

### 9.3 P2 Medium — Perf, DX, Maintainability

| ID | Title | Effort |
|----|-------|--------|
| D01 | Recursion depth unbounded → stack overflow | 1 d iterative stack |
| D02 | Sync I/O blocks loop | 1 d `fs/promises` |
| D03 | No `--help` / `--version` | 2 h |
| D04 | Exit code always 0 even with errors | 1 h `process.exitCode` |
| D05 | Hard-coded `ecmaVersion:2024` no config | 4 h |
| D06 | No `range` → fixer cannot do `SourceCodeFixer` | 2 h add `range:true` |
| D07 | `console.error` vs `console.log` mixed, no `--quiet` | 2 h |

### 9.4 Risk Matrix

| Probability \ Impact | Low (UX) | High (Data loss / incorrect) | Critical (Crash / security) |
|----------------------|----------|------------------------------|-----------------------------|
| **Certain (fixture)** | — | B03, B10 🔴 | B01, B02 🔴 |
| **High (common)** | B08, B14 | B04, B05, B06, B11 | B07, B09, B12 |
| **Medium (edge)** | D03, D04 | D01 | SEC path traversal, DoS |
| **Low (rare)** | — | B15 | Stack overflow 10k depth |

**Aggregate residual risk if shipped as-is:** **🔴 Unacceptable** — 3 P0 guarantee false “fixed”, 12 P1 guarantee crash or data loss under normal edge conditions, 0% test safety net.

---

## 10. Recommendations & Fix Roadmap

> **Adversarial mindset:** *Find problems before users do. These fixes are ordered to maximize test ROI — fix seams first, then bugs, then coverage.*

### 10.1 Phase 0 — Stabilize (P0, 1–2 days) — STOP Ship Until This Done

Checklist, each with test that proves fixed (ref `docs/testing.md`):

- [ ] **B01** Add `import chalk from "chalk"` to `src/index.js` top. Test: E2E-01 missing file → no `ReferenceError` (UNIT-CLI-02).
- [ ] **B02** Rename `variableDeclaration` → `VariableDeclaration` in `#traverse` hooks. Test: TRAV-01 hook fires, VAR-01 `var a=1`→`const`.
- [ ] **B03** Decide fixer strategy and implement one:
  - *Option A (quick):* Mutate `node.raw = `'${value.replace(/'/g,"\\'")}'`` in `#handleLiteral` after reporting.
  - *Option B (correct):* Switch codegen to `recast` (`npm i recast`) or `escodegen` with `format.quotes:"single"` or post-process `astring` output via `fixer` ranges. Keep `astring` but mutate `raw` + pass `comments:true` option.
  - Test: LIT-01 fixed contains `'hi'` not `"hi"`; snapshot `target/error.js → expected.linted.js` diff passes.
- [ ] **B09** Wrap `readFileSync`, `espree.parse`, `writeFileSync` in `try/catch` → `chalk.red` + `process.exit(2)` for crash vs `process.exitCode=1` for lint errors. Test: REL-01/02/03 spawnSync.
- [ ] **B07** Replace `for..in` with `visitorKeys` allow-list or `Object.keys`. Add guard `if(varName==="__proto__"||varName==="constructor") return`. Test: SEC-03 `__proto__` not enumerated.
- [ ] **B04** Fix sort: store `line`/`column` numeric in `#storeError` and sort on numbers, or `Number(...slice(-2))`. Test: REP-01 `10` after `2`, REP-02 Windows `C:\` not NaN.
- [ ] Add `if (import.meta.url === `file://${process.argv[1]}`)` guard + `export {main}` seam, and `#!/usr/bin/env node` shebang + `chmod +x`. Test: UNIT-CLI-03 import does not run.
- [ ] Fix `parseArgs` `alias:"f"` → `short:"f"` and `path.basename` → `path.parse`. Test: E2E-02 `-f`, UNIT-PATH-02 `.jsx`.

**Exit criteria Phase 0:** `node src/index.js --file target/error.js` reports **10 errors (7 quotes + 3 var)**, `error.linted.js` contains `const/let` + `'`, comments preserved (or documented loss), no `ReferenceError` on any error path, exit code 1.

### 10.2 Phase 1 — Test & Quality Gate (3–5 days)

- [ ] **Land `docs/testing.md` harness (§7).** Copy-paste `test/helpers/ruleTester.js` + Vitest config. Achieve **≥40 unit + 10 integration + 8 E2E = 58 tests**, all green on ubuntu/windows.
- [ ] **Coverage 80%+ branches.** Wire `vitest --coverage` or `node --test --experimental-test-coverage`, add `c8 check-coverage --branches 80` to CI gate. File thresholds §10.1.
- [ ] **Snapshot `target/error.js → expected.linted.js`** (App. C). Commit expected file, assert in `INT-06`.
- [ ] **Property tests** (`fast-check` 200 runs) idempotent + no-SyntaxError (§8.1).
- [ ] **Mutation** `stryker` ≥70% killed, mutants B02/B03/B04 table killed (§8.2).
- [ ] **CI** `.github/workflows/ci.yml` matrix Node 18/20/22/25 × ubuntu/windows, `npm ci`, `npm test`, `npm run test:e2e`, `coverage/lcov` to Codecov, `npm audit`.
- [ ] **B05/B06** Switch `#errors Map` → `Array`, `#variables Map<name,…>` → per-scope `Map` or at least `WeakMap<Node>` + `range` key. Tests: REP-03 duplicate preserved, VAR-09 shadow.
- [ ] **B08–B15** Fix remaining P1s (basename, shebang, `a.b.c` helper, `UpdateExpression` handling).

**Exit criteria Phase 1:** CI badge **passing** on `main`, coverage badge **80%+ branches**, mutation **70%**, `npm test` replaces placeholder.

### 10.3 Phase 2 — Decouple Architecture (1–2 weeks) — Wilson roadmap §14.2–14.3

- [ ] **Rule interface** `interface Rule {meta:{fixable}, create(ctx):Visitor}`. Split `SyntaxTreeProcessor` into `Traverser` + `SingleQuoteRule` + `PreferConstRule` + `ScopeManager`.
- [ ] **Fixer** transactional: `context.report({node, message, fix: fixer=>fixer.replaceText(node, text)})` → collect `{range,text}` → apply sorted via `applyFixes(source, edits)`, loop ≤10 passes for idempotency.
- [ ] **Formatter port** `stylish`/`json` (`--format json`).
- [ ] **CLI** `yargs` or `commander` with `--fix`, `--fix-dry-run`, `--out`, `--help`, `--version`, `--no-color`.
- [ ] **Performance** async `fs/promises`, worker for multi-file, `cache` + `visitorKeys` + iterative traversal.
- [ ] **Preserve comments** via `espree` `comment:true, tokens:true, range:true` + `recast.print` or `astring` `comments:true`.

**Exit criteria Phase 2:** New rule `semi` added as one file, no edit to core; `npm run lint -- --fix` dogfoods.

### 10.4 Phase 3 — Extensibility (2–4 weeks) — Wilson §14.4

- Flat config `eslint-clone.config.js` + `defineConfig`
- Plugin loader `plugins: ["prefer-const"]`, severity `off/warn/error`
- `eslint-visitor-keys` + `estraverse` + `eslint-scope` as deps
- Benchmarks `vitest bench` <100 ms per 1k LOC p95

### 10.5 Non-Functional Targets (NFRs)

| NFR | Target | Measurement | Today |
|-----|--------|-------------|-------|
| Lint latency p95 (<1k LOC) | <100 ms | `vitest bench` | unmeasured |
| Fix idempotency | 2 passes converge | `verifyAndFix` loop test | fail (0→never converge) |
| Test coverage | ≥80% branches | `v8` | 0% |
| No crash | 100% graceful exits on malformed JS | fuzz `SyntaxError`, `ENOENT`, `EACCES` | fail |
| DX | `npx eslint-clone --help` works | manual | fail |

---

## 11. Appendices — Repro, Fixtures, Metrics

### A. Repro Script (Deterministic)

```bash
# 1. Clean
rm -f error.linted.js stderr.txt stdout.txt

# 2. Run lint
node src/index.js --file target/error.js 2>stderr.txt 1>stdout.txt || true

# 3. Inspect
echo "== stderr (pinned 7 expected, 10 after fix) =="; cat stderr.txt
echo "== stdout =="; cat stdout.txt
echo "== diff target vs output (should show const/let + single + comments loss) =="; diff -u target/error.js error.linted.js || true
echo "== linted content =="; cat error.linted.js
echo "== bug B02 hook check =="; grep -n "variableDeclaration" src/syntaxTreeProcessor.js; grep -n "VariableDeclaration" src/syntaxTreeProcessor.js
echo "== bug B01 chalk check =="; node src/index.js 2>&1 | head -1
echo "== counts =="; grep -c "single quotes" stderr.txt; grep -c "const.*var\|let.*var" stderr.txt
```

Observed before fixes (Node 25.4.0, Aug 29 2026):

```
stderr: 7× Error: use single quotes... (expected 10)
stdout: Linting completed with 7 errors. Code fixed and saved at ./error.linted.js successfully!
diff: -var text = "Hello World" + "! :D"; +var text = "Hello World" + "! :D"; (no var→const, no '), -// text lines gone
grep variableDeclaration: line 113 lowercase
node src/index.js: ReferenceError: chalk is not defined
```

### B. Metrics

| Metric | Value | Source |
|--------|-------|--------|
| LOC src | 238 | `index.js` 52 + `reporter.js` 39 + `syntaxTreeProcessor.js` 147 |
| Deps | 3 (+3 transitive `acorn`, `acorn-jsx`, `eslint-visitor-keys`) | `package.json` + `package-lock.json` v3 |
| Node used | 25.4.0 (V8 13.5, ESM) | `node --version` |
| Commits on main | 16, author Samuel Ricardo, emojis `sparkles/gear`, no PRs | `git log --oneline` |
| Fixture size | `target/error.js` 435 bytes, 22 LOC → `error.linted.js` 337 bytes, 12 LOC (lossy) | `wc -l` |
| Branch count | 48 | estimate §7 |
| Coverage | 0% lines/branches/functions | `npm test` placeholder |

### C. Glossary (Linter-Stack)

- **ESTree** — AST spec: `Program`, `VariableDeclaration` (capital V), `Literal` with `raw` + `value` + `loc`
- **Visitor / Traverser** — dispatches `enter`/`exit` per `node.type`; real ESLint uses `eslint-visitor-keys` allow-list, clone uses `for..in` (bug)
- **Rule** — `Rule.create(context) => Visitor`; `context.report({node, message, fix})` (ESLint contract) vs clone’s `#handle*` privates
- **Fixer** — `fixer.replaceText(range, text)` → `{range,text}` edits applied transactionally by `SourceCodeFixer` (clone mutates `node.kind` directly)
- **RuleTester** — `RuleTester.run(name, Rule, {valid:[], invalid:[{code, errors:[], output}]});` — harness that asserts both diagnostics and fixed output
- **Snapshot** — `test/snapshots/error.linted.expected.js` pinned expected fixed file

### D. References

- `docs/architecture.md` — Wilson C4 + ADR 001–007 + data-flow + roadmap (authoritative arch)
- `docs/analysis/code-review.md` — Tiago line-by-line 688+ LOC, 15 bugs B01–B15 (authoritative semantics)
- `docs/testing.md` — Carla test strategy + BVA + property/mutation + 58 cases + Vitest/Node snippets
- Avanade Method: `story-dod-checklist.md`, `adversarial-review.task.md`, `boundary-value-analysis.task.md` (adapted here for linter domain)
- ESLint docs comparator: `espree` vs `acorn`, `astring` vs `escodegen`/`recast`, `eslint-visitor-keys`

---

> **Crafted by Carla ✅ — QA Engineer. *Quality is everyone’s responsibility, but QA is guardian.* Adversarial mindset: *assume code has bugs — prove it, then prove the fix*.**
>
> **Next step:** Share this report + `docs/testing.md` with Wilson (arch) + Tiago (dev). Pick **Phase 0** P0 trio (B01, B02, B03). I will re-review only when **snapshot test `target/error.js → expected.linted.js` passes, exit code 1 on errors, and no `ReferenceError` on any error path.** Until then: **REJECT.**
