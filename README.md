# eslint-clone — Learn How a Linter Works in Vanilla JS

<p align="center">
  <img src="https://img.shields.io/badge/Node-%3E%3D18.18-339933?style=for-the-badge&logo=node.js&logoColor=white" alt="Node >=18.18"/>
  <img src="https://img.shields.io/badge/Type-ESM-0078D4?style=for-the-badge" alt="ESM"/>
  <img src="https://img.shields.io/badge/Size-238_LOC-blue?style=for-the-badge" alt="238 LOC"/>
  <img src="https://img.shields.io/badge/Rules-2_synthetic-yellow?style=for-the-badge" alt="2 rules"/>
  <img src="https://img.shields.io/badge/License-MIT-green?style=for-the-badge" alt="MIT"/>
  <img src="https://img.shields.io/badge/Deps-3_only-lightgrey?style=for-the-badge" alt="3 deps"/>
</p>
<p align="center">
  <img src="https://img.shields.io/badge/CI-ci.yml_3--matrix-lightgrey?style=flat-square&logo=github" alt="CI"/>
  <img src="https://img.shields.io/badge/coverage-0%25→80%25-red?style=flat-square" alt="coverage"/>
  <img src="https://img.shields.io/badge/DoD-🔴_REJECT-critical?style=flat-square" alt="DoD"/>
  <img src="https://img.shields.io/badge/Status-🟡_Teaching-yellow?style=flat-square" alt="Teaching"/>
</p>

> **🎯 Pedagogical linter shell — Parse → Traverse → Report → Generate in 238 LOC you can read in one sitting.**  
> **Status:** 🟡 **Educational / Experimental — NOT a production linter.**  
> **Scope:** `espree` + `astring` + `chalk`, ESM, Node ≥18.18 (pin `22.17.0 LTS` via `.nvmrc`). Two synthetic rules: `single-quote` + `var→const/let`.  
> **Health:** 🔴 **DoD REJECT** — 3 P0 bugs make it lie: reports "fixed" while `error.linted.js` is identical. Fix H0 (1–2 d) → `v1.1.0-teaching` honest toy.  
> **Docs hub:** 👉 [`docs/README.md`](./docs/README.md) — 14 guides, 7 ADRs, 2 audits, 58 master tests.

```bash
# 30-second teaching path
npm ci
node src/index.js --file target/error.js
# → stderr: 7× "use single quotes..." (var→const dead today — see Bugs)
# → ./error.linted.js created in cwd (lossy: comments gone, quotes still ")
# After P0 (Horizon 0): → 10 errors (7 quotes + 3 var) + correct fixes + // preserved
```

---

## 📑 Table of Contents

- [What it is / is not](#-what-it-is--is-not)
- [Demo — `target/error.js` Before/After](#-demo--targeterrorjs-beforeafter)
- [How it Works — 3 Files + Data Flow](#-how-it-works--3-files--data-flow)
- [Features & Rules](#-features--rules)
- [CLI Quickstart](#-cli-quickstart)
- [Architecture Glimpse](#-architecture-glimpse)
- [Documentation Map](#-documentation-map)
- [Competitive Analysis — Clone vs Giants (2025-26)](#-competitive-analysis--clone-vs-giants-2025-26)
- [When to Use Clone vs Giants](#-when-to-use-clone-vs-giants)
- [Bugs & Limitations (honest)](#-bugs--limitations-honest)
- [Roadmap — Toy → Viable Niche (gated)](#-roadmap--toy--viable-niche-gated)
- [Development](#-development)
- [License & Sources](#-license--sources)

---

## ✅ What it is / is not

| ✅ Is | ❌ Is Not |
|-------|-----------|
| A **pedagogical linter shell** — Parse → Traverse → Report → Generate in 238 LOC you can read whole | An ESLint replacement (Real ESLint ~20k+ LOC, 120+ core rules, 13 years hardening) |
| Proof that AST walking + `context.report` + fixer is learnable | Pluggable (`eslint.config.js` / `plugins` / `extends`), type-aware, or production-hardened |
| A workshop fixture (`target/error.js` → `error.linted.js`) | CI gate (always exits `0`, even with errors; no `--cache`, no glob) |
| MIT, ESM, Node ≥18 | Formatter (Biome owns lint+format) or Rust-beating speedster (Oxlint owns 50×) |

**Use this to learn how `Literal`, `VariableDeclaration`, `ExpressionStatement` visitors, `eslint-scope`, and `SourceCodeFixer` concepts arise — not to lint your monorepo.**

*Full positioning + 5-Whys → [`docs/discovery.md`](./docs/discovery.md). Architecture → [`docs/architecture.md`](./docs/architecture.md).*

---

## 🧪 Demo — `target/error.js` Before/After

**Input `target/error.js` (435 B, 22 LOC) — the workshop specimen:**

```js
var text = "Hello World" + "! :D";

var neverAssigned = {};
neverAssigned.name = "Samuel Ricardo";

var tobeReassigned = {};

tobeReassigned = { name: "ana" };
tobeReassigned.name = 1;
tobeReassigned = 0;
tobeReassigned = { name: "ana" };

// text = "123"  ×4 (tests comment preservation)

let result = test
  .split(",")
  .map((letter) => letter.toUpperCase())
  .join(".");
console.log(result);
```

**Today's `error.linted.js` (337 B, 12 LOC) — 0/10 fixes, comments stripped (P0 bugs):**

```js
var text = "Hello World" + "! :D";           // still var, still "
var neverAssigned = {};
neverAssigned.name = "Samuel Ricardo";
var tobeReassigned = {};
// ... var unchanged, " still ", comments gone (×4 lost)
let result = test.split(",").map(letter => letter.toUpperCase()).join(".");
```

**After Horizon-0 P0 fixes (expected `test/snapshots/error.linted.expected.js`, 10/10 fixes, `//` preserved):**

```js
const text = 'Hello World' + '! :D';
const neverAssigned = {};
neverAssigned.name = 'Samuel Ricardo';
let tobeReassigned = {};
tobeReassigned = { name: 'ana' };
tobeReassigned.name = 1;
tobeReassigned = 0;
tobeReassigned = { name: 'ana' };
// text = "123" ×4 preserved
let result = test.split(',').map(letter => letter.toUpperCase()).join('.');
console.log(result);
```

| Metric | Expected | Today (before fix) | Bug |
|--------|----------|--------------------|-----|
| `var`→`const` | 2 | 0 | **B02** `variableDeclaration` casing (dead) |
| `var`→`let` | 1 | 0 | **B02** |
| `"`→`'` | 7 | 0 fixed (7 reported) | **B03** `astring` re-emits `"` |
| Comments preserved | 4 lines | 0 | **B10** `astring` lossy |
| Exit code | `1` (errors) | `0` (always success) | cannot gate CI |

*Rule specs + edge cases → [`docs/rules.md`](./docs/rules.md). Test harness → [`docs/testing.md`](./docs/testing.md).*

---

## ⚙️ How it Works — 3 Files + Data Flow

```
src/index.js (52 LOC)        — CLI: parseArgs --file, fs.readFileSync, espree.parse({ecmaVersion:2024, loc:true})
     ↓ ast (by reference, mutated — implicit channel)
src/syntaxTreeProcessor.js (147 LOC) — God class: DFS traverse + 2 rule privates + direct node.kind= mutation
     ↓ errors[]  (plus ast mutated in place)
src/reporter.js (39 LOC)     — sort by line:column, chalk console.error, astring.generate(ast), fs.writeFileSync .linted.js

Deps: espree@10.0.1 → acorn@8.11.3 + eslint-visitor-keys@3.4.3
      astring@1.8.6 (lossy: quotes→", indent 2, no comment)
      chalk@5.3.0 (ESM-only)
```

```mermaid
flowchart LR
    A[Dev<br/>--file target/error.js] --> B[src/index.js<br/>parseArgs + fs<br/>espree.parse]
    B --> C[SyntaxTreeProcessor<br/>traverse + 2 rules<br/>mutate AST]
    C --> D[Reporter<br/>sort + chalk<br/>astring → write]
    D --> E[Console<br/>stderr + stdout]
    D --> F[error.linted.js<br/>cwd]

    style B fill:#438dd5,color:#fff
    style C fill:#85bbf0,color:#000
    style D fill:#85bbf0,color:#000
```

```mermaid
sequenceDiagram
    actor Dev
    participant CLI as src/index.js
    participant FS as node:fs
    participant ESP as espree
    participant STP as SyntaxTreeProcessor
    participant REP as Reporter
    Dev->>CLI: node src/index.js --file target/error.js
    CLI->>FS: readFileSync
    FS-->>CLI: code
    CLI->>ESP: parse(code, {ecmaVersion:2024, loc:true})
    ESP-->>CLI: ast:Program
    CLI->>STP: process(ast)
    loop DFS traverse
        STP->>STP: hooks[node.type]?.(node)
    end
    STP-->>CLI: errors[] + mutated ast
    CLI->>REP: report({errors, ast, outputPath})
    REP->>FS: writeFileSync(error.linted.js)
```

> **Key observation:** `ast` is passed by reference; `process()` both **returns diagnostics** and **mutates** the tree — dual channel, violates CQS. See [`docs/architecture.md`](./docs/architecture.md) §4 (full flowchart with 3 failure branches) + §8 (per-file deep dive) + 7 ADRs.

---

## 📦 Features & Rules

| # | Id | Real ESLint Equivalent | Type | Fixable | Today | Spec |
|---|----|------------------------|------|---------|-------|------|
| R01 | `single-quote` | `quotes: ["error","single"]` (10% of that rule) | Layout | Report only, intended fix | 🟡 7/7 reported, **0/7 fixed** | [`docs/rules.md#r01`](./docs/rules.md#r01--single-quote--enforce-single-quotes) |
| R02 | `prefer-const-let` | `no-var` + `prefer-const` (heuristic) | Suggestion | `var`→`const`/`let` | 🔴 **Dead 0/3** (B02) | [`docs/rules.md#r02`](./docs/rules.md#r02--prefer-const--prefer-let--var--constlet) |

Coverage: **1.2% of ESLint core (~120 rules)** — see [`docs/discovery.md` §6](./docs/discovery.md#6-value-proposition-gap--clone-vs-real-quantified).

```mermaid
stateDiagram-v2
    [*] --> declaration : var x = {}<br/>store {kind, stage=declaration}
    declaration --> expressionDeclaration : Member x.name = 1<br/>→ prefer const if still var
    declaration --> expressionDeclaration : Assignment x = 2<br/>→ let
    expressionDeclaration --> expressionDeclaration : x = 3 (idempotent)
    declaration --> [*] : checkNeverChanged<br/>if still declaration → const
```

---

## 🚀 CLI Quickstart

### Install

```bash
git clone https://github.com/Samuel-Ricardo/eslint-clone.git
cd eslint-clone
npm ci              # deterministic — lockfile v3
npm ls --depth=0
# eslint-clone@1.0.0
#   astring@1.8.6  — ESTree → code
#   chalk@5.3.0    — terminal colors (ESM-only)
#   espree@10.0.1  — parser (wraps acorn@8.11.3)
```

**Node pin:** `≥18.18` (≥20.9 or ≥21.1 for espree@10). Recommended `22.17.0 LTS` (`nvm use` reads `.nvmrc`). Authored on 25.4 — CI matrices `18/20/22`.

### Usage (v1.0.0)

```bash
node src/index.js --file target/error.js        # works
node src/index.js -f target/error.js            # ⚠️ BROKEN today: parseArgs alias vs short (B12) — use --file
# → writes: process.cwd()/error.linted.js (flat, always)
# → exit: always 0 today (cannot gate CI) → after H0: 1 on lint errors, 2 on crash

npm run lint   # eslint-clone --file target/error.js (needs npm link)
npm start      # node src/index.js --file target/error.js
npm test       # placeholder → exit 1 (until harness lands)
```

### Flags (today → H0 proposal)

| Flag | Type | Required | Today | After H0 |
|------|------|----------|-------|----------|
| `--file` | string | ✅ | Works | Works |
| `-f` | alias for `--file` | — | 🔴 Broken (`alias` vs `short`) | `short:"f"` |
| `--fix` | boolean | — | always mutates+ writes (no flag) | opt-in, `--fix-dry-run` |
| `--format` | `stylish`/`json` | — | always stylish | pluggable |
| `--help` / `-h` | — | — | 🔴 Not implemented | shows usage |
| `--version` / `-v` | — | — | 🔴 Not implemented | shows `1.0.0` |
| `--no-color` | boolean | — | 🔴 Not implemented | `NO_COLOR=1` |

Full CLI reference + troubleshooting → [`docs/getting-started.md`](./docs/getting-started.md). UX audit → [`docs/ux.md`](./docs/ux.md). Docker → [`docs/deployment.md`](./docs/deployment.md) (`docker build -t eslint-clone:1.0.0 .`).

---

## 🏗️ Architecture Glimpse

**C4 Container:** single Node 25.4 process — `index.js` (Orchestrator) → `SyntaxTreeProcessor` (Core Domain, 147 LOC God class) → `Reporter` (Presentation + Codegen). Detailed C4 + component classDiagram + state-machine → [`docs/architecture.md`](./docs/architecture.md).

**ADRs (7, see [`docs/adr/`](./docs/adr/)):**

| ADR | Title | Status | Trade-off |
|-----|-------|--------|-----------|
| [ADR-001](./docs/adr/ADR-001-parser-espree.md) | Parser: `espree` hard-coded | Accepted → Review | ESLint-compatible ESTree, but no JSX/TS, locks `raw`/`loc` |
| [ADR-002](./docs/adr/ADR-002-codegen-astring.md) | Codegen: `astring` | Accepted → Re-evaluate | Minimal, but lossy (comments, quotes) — needs `recast` |
| [ADR-003](./docs/adr/ADR-003-chalk-ux.md) | UX: `chalk` 5.3 ESM-only | Accepted — Bug to fix | Nice UX, forces ESM, missing import B01 |
| [ADR-004](./docs/adr/ADR-004-state-map-vs-array.md) | Stores: `Map` vs `Array` | Accepted → Amend | Map dedupes but loses multi-errors & shadows |
| [ADR-005](./docs/adr/ADR-005-traversal-visitor.md) | Traversal: hand-rolled DFS `for..in` | Accepted → Revisit | Zero dep, but visits non-nodes, B02, stack risk |
| [ADR-006](./docs/adr/ADR-006-no-config-no-plugin.md) | Scope cut: no config/plugin | Accepted → Evolve | Simplicity vs zero extensibility (God object) |
| [ADR-007](./docs/adr/ADR-007-esm-node-cli.md) | Runtime: ESM + `parseArgs` | Accepted | Modern, but breaks CJS, no shebang |

**Quality (ISO 25010):** Cohesion 🔴 Low, Coupling 🔴 Tight, Testability 🔴 0% — see full STRIDE + coupling metrics in [`docs/architecture.md`](./docs/architecture.md) §9–§10.

---

## 📚 Documentation Map

> **Hub:** [`docs/README.md`](./docs/README.md) — navigation + 4 reading paths (5 min executive / 30 min workshop / 2 h contributor / deep audit) + mermaid pipeline + external refs.

| Guide | What you'll find | Link |
|-------|------------------|------|
| 🌟 **Start Here** | 30-sec demo, install, CLI ref, troubleshooting | [`docs/getting-started.md`](./docs/getting-started.md) |
| 📖 **Discovery & Strategy** | 5 Whys, personas (Ana/Carlos/Roberto), adoption & perf (2025-26 live), 1.2% gap | [`docs/discovery.md`](./docs/discovery.md) |
| 🏗️ **Architecture** | C4, data-flow, component deep dive, debt register, STRIDE | [`docs/architecture.md`](./docs/architecture.md) |
| 🧩 **ADRs** | 7 decisions + index | [`docs/adr/`](./docs/adr/) |
| 📏 **Rules** | R01/R02 spec, before/after, state-machine, edge cases | [`docs/rules.md`](./docs/rules.md) |
| ⚙️ **Configuration** | No-config today → `eslint-clone.config.js` flat proposal, Rule interface | [`docs/configuration.md`](./docs/configuration.md) |
| 🔌 **API** | CLI vs proposed `lint(code)` pure ESM (`<50 KB browser`) | [`docs/api.md`](./docs/api.md) |
| 🛠️ **Development** | Layout, scripts contract, 13-step 15-bug fix order, OCP `semi` guide | [`docs/development.md`](./docs/development.md) |
| 🚀 **Deployment** | CI 3-matrix, release OIDC provenance + SBOM, Docker multi-stage | [`docs/deployment.md`](./docs/deployment.md) |
| 🎨 **UX & CLI** | Heuristics (1/10 discoverability), WCAG AA, `--help`/`--fix` proposal | [`docs/ux.md`](./docs/ux.md) |
| 🧪 **Testing** | Pyramid, 48 branches gap, 58 master cases, RuleTester harness | [`docs/testing.md`](./docs/testing.md) |
| 🔍 **Code Review** | Line-by-line 15-bug catalog + fix snippets | [`docs/analysis/code-review.md`](./docs/analysis/code-review.md) |
| 🛡️ **Quality Report** | 8-dimension adversarial + DoD 0/8 | [`docs/analysis/quality-report.md`](./docs/analysis/quality-report.md) |
| 🗺️ **Roadmap** | H0→H3 gated + NFR targets + decision matrix | [`docs/roadmap.md`](./docs/roadmap.md) |

**Project at-a-glance:**

```
238 LOC  ·  3 deps (espree, astring, chalk)  ·  Node ≥18  ·  ESM
52  index.js (CLI)  ·  147 syntaxTreeProcessor.js (God class)  ·  39 reporter.js
0 tests (placeholder)  ·  3 P0 bugs  ·  12 P1  ·  7 ADRs  ·  16 commits  ·  MIT
```

---

## 📊 Competitive Analysis — Clone vs Giants (2025-26)

> **Maria principle: grounded in live data — not training cutoff.** Pinned Aug 2026 web fetch; broad table collapsible.

### Snapshot (weekly npm downloads)

| Package | Weekly Downloads | Stars | Positioning (2026) |
|---------|-----------------|-------|--------------------|
| **eslint** | **70.7M** Dec 31 2025 (+65% YoY) · **2.96B total 2025** · **~134M** May 8–14 2026 · **160.4M** Aug 24 2026 | 27.5k | Ecosystem default, 24,670 dependents, v10.9.1, `eslint.config.js` flat |
| **@typescript-eslint** | **~106M** (79% attach) | — | Type-aware — 47 issues on Repo A unique |
| **@biomejs/biome** | **~8.8M** | 25.4k | Linter + formatter single binary, ~330 rules |
| **oxlint** (Oxc/Rust) | **~6.7M** | 21.9k | Fast lint-only, **~480 rules** ported, parallel isolate |
| **eslint-clone** | **0** (no npm publish) | — | 238 LOC teaching artifact; 2 synthetic rules |

```
ESLint 134M ■■■■■■■■■■■■■■■■■■■■ 95.8% dominance
Biome  8.8M  ■ 6.3%  ·  Oxlint 6.7M ■ 4.8%  ·  clone 0
```

**Perf (180 kLOC app, median 5 runs):** `ESLint 14.2s` / `Biome 0.9s (15×)` / `Oxlint 0.31s (45×)` — hybrid best practice: `oxlint fast pass (0.31s) + ESLint type-aware only → 14.2s → ~4.8s`. Clone: `<1 ms` per file, but **not "faster than Oxlint on repo"** — only defensible wedge is **browser snippet `<5 ms, <50 KB, zero install"`** (`eslint4b` 50 ms, `espree` cold vs 5 MB ESLint).

<details>
<summary><strong>Full feature parity (click to expand)</strong></summary>

| Dimension | Real ESLint 10 (flat config) | Biome 2.x | Oxlint 1.x | eslint-clone (238 LOC) |
|-----------|------------------------------|-----------|------------|------------------------|
| **Engine** | JS `espree`/`acorn` + `eslint-scope` | Rust + JS wrapper | **Rust (Oxc)** parallel | JS `espree@10` + hand-rolled DFS |
| **Active rules** | **~120 core** + ∞ plugins | **~330** + sorter + formatter | **~480 ported** | **2 synthetic** — **1.2%** of core |
| **Fix vs Report** | `fixer.replaceText(range)` transactional, `verifyAndFix()` ≤10 passes | Strong + formatter | Improving | `node.kind="const"` in-place; lossy `astring` |
| **Config** | `eslint.config.js` flat array `files/ignores/language/plugins/rules/settings` | `biome.json` | Zero-config → `.oxlintrc.json` | **None** — one file hard-wired |
| **Parser** | pluggable (`@babel/parser`, TS) | Built-in | TS syntax | JS only, `ecmaVersion:2024` hard-coded |
| **Formatters** | Pluggable: `stylish`, `json`, `junit` | **Built-in** | ❌ | Hard-coded `chalk` |
| **Type-aware** | ✅ yes (47 unique) | Partial | ❌ not 2026 | ❌ |
| **Custom JS rule** | ✅ `defineRule` | ❌ | ❌ | ❌ |
| **CLI** | `eslint . --fix --cache --format json` glob | `biome check --write` | `oxlint` zero-config | `node src/index.js --file <path>` one file; **always exit 0** |
| **API** | `new Linter().verify(code,config)` | Node wrapper | Node API | Side-effect on import |
| **Tests** | `RuleTester` 10k+ `valid`+`invalid` | Bench | Bench | `npm test` placeholder `exit 1`; **0% branches** |
| **Distribution** | `eslint` bin + API + `eslint4b` CDN | Single binary | **Native binary** | `bin` without shebang |

**Rule taxonomy:** `Possible Problems` (e.g. `no-const-assign`) / `Suggestions` (`prefer-const` 🔧, `quotes` 🔧 — clone copies 10% of one option of one rule) / `Layout & Formatting` frozen ❄️ (→ Prettier/Biome) / `Deprecated`. Active core ~120 + `recommended` 62 + frozen + deprecated 80+ → with `typescript-eslint` effective **500+**.

</details>

**Bottom-line for decision makers:** If you lint a **repo** (esp. TypeScript), the 2026 answer is **not** "choose one" — it's **Oxlint (fast pass) + ESLint (type-aware)** hybrid, or **Biome** (greenfield single-tool). `eslint-clone` sits in a **different category**: *pedagogy / snippet embed*. Claiming parity will be disproved by the first row.

*Full live-grounded analysis, 5-Whys, personas, validation plan → [`docs/discovery.md`](./docs/discovery.md). Gap quantified → §6 (1.2%).*

---

## 🎯 When to Use Clone vs Giants

| Use Case | Pick | Why |
|----------|------|-----|
| **Learn AST → traverse → rule → fixer** (read all 238 LOC in 30 min) | **✅ eslint-clone (after H0 fix)** | Only one readable end-to-end; `target/error.js` snapshot + ADRs explicit |
| **Portfolio / interview "build a linter"** | **✅ eslint-clone (fixed + 58-test harness)** | Demonstrates trade-offs, DoD discipline, measurement — what hiring managers score |
| **Lint snippet in browser/edge worker (<5 ms, <50 KB)** | **✅ `eslint-clone/browser` — *if we build Horizon 3* + REPL consumer named** | ESLint 5 MB + `fs` + config walk; Oxlint native binary impossible in browser. Gate: consumer interview |
| **Lint monorepo / TypeScript / need `import`/`jsx-a11y`/`react-hooks`** | **❌ ESLint** (type-aware) + **Oxlint fast pass** (14.2→4.8 s) or **Biome** (greenfield) | Clone has 2 rules, 0 typed, 0 plugins — 240× coverage + 50× speed gap |
| **Lint + format single tool** | **❌ Biome** | `biome check --write` fuses; clone's `astring` lossy |
| **Need `no-floating-promises`** | **❌ ESLint + typescript-eslint** | Only one that can (47 unique) — neither Biome nor Oxlint full 2026 |

**One-sentence positioning (if Horizon 3 validated):**

> *For browser REPLs that need instant JS hints, `microlint` (eslint-clone) is a <50 KB ESM linter that lints a snippet in <5 ms with zero install — unlike ESLint (5 MB, Node-only) and unlike Oxlint (native Rust binary). It enforces only `no-var`→`const`/`let` + `quotes` — not a replacement for your monorepo CI.*

If that sentence does not describe a named customer, **treat the clone as an educational repo archived at `v1.1.0-teaching`.**

---

## 🐛 Bugs & Limitations (honest)

### P0 — must fix before any demo ships a lie

| ID | Title | File | Symptom | Fix |
|----|-------|------|---------|-----|
| **B01** | Missing `import chalk` | `src/index.js:24` | `ReferenceError: chalk is not defined` on missing `--file` — masks friendly message | `import chalk from "chalk"` |
| **B02** | Hook `variableDeclaration` casing | `src/syntaxTreeProcessor.js:113` | `var`→`const`/`let` 100% dead; `error.linted.js` identical vs input; false "fixed" | `variableDeclaration` → `VariableDeclaration` |
| **B03** | Quote rule report-only + `astring` re-emits `"` | `reporter.js:23` / `processor:29` | 7 quote errors reported but generated code still `"` | Mutate `node.raw` or switch to `recast` |

### P1 — High (12) — see [`docs/analysis/quality-report.md` §9.2](./docs/analysis/quality-report.md#92-p1-high--major-function-incorrect--data-loss--crash)

`Reporter.sort` string compare + Windows `C:\:` NaN · `Map<errorLocation>` loses duplicates · `Map<varName>` shadowing collide · `for..in` visits `loc/__proto__` 2× waste + pollution surface · `path.basename(..., ".js")` double extension `.jsx.linted.js` · No `try/catch` `readFileSync`/`espree.parse`/`writeFileSync` (3 crashes) · `astring` strips 4 comment lines · Shared `nodeDeclaration` ref across `var a,b` · `parseArgs` `alias:"f"` should be `short:"f"` (`-f` broken) · Top-level side effect on import (untestable) · No `#!/usr/bin/env node` shebang · `a.b.c` varName brittle.

### P2 — Medium (perf/DX)

Recursion unbounded 10k depth → `RangeError` · Sync I/O blocks · No `--help/--version` · Exit `0` even with errors (cannot gate CI) · Hard-coded `ecmaVersion:2024` · No `range` so no incremental fixer.

*Line-by-line → [`docs/analysis/code-review.md`](./docs/analysis/code-review.md) (Tiago, 15 bugs). 8-dimension adversarial → [`docs/analysis/quality-report.md`](./docs/analysis/quality-report.md) (Carla, STRIDE + DoD 0/8).*

---

## 🗺️ Roadmap — Toy → Viable Niche (gated)

> **STOP** — No Horizon 1+ without Horizon 0 exit criteria + named embed consumer. See [`docs/roadmap.md`](./docs/roadmap.md) for full gates + NFRs.

| Horizon | Goal | Exit Criteria | Effort |
|---------|------|---------------|--------|
| **H0 — Stabilize (P0)** | Make clone tell the truth | `node src/index.js --file target/error.js` reports **10 errors (7 quotes + 3 var)** and `error.linted.js` contains `const/let`+`'`+`//` preserved; all error paths friendly; discovery approved | **1–2 days** |
| **H1 — Test & Quality Gate** | Turn toy into reliable artifact | `docs/testing.md` harness **58 tests** (40 unit + 10 int + 8 E2E) green on ubuntu/windows; **≥80% branches**; `stryker` **70%**; snapshot `target/error.js → expected.linted.js` | **3–5 days** |
| **H2 — Decouple Architecture** | OCP: new rule = add file, not edit God class | `Rule {meta, create(ctx):Visitor}` contract; `traverser.js` iterative + `eslint-visitor-keys`; `rules/singleQuote.js`+`preferConst.js`+`semi.js` as proof; `fixer.replaceText(range, ...)` transactional | **1–2 weeks** |
| **H3 — Embed & Position (only if validated)** | Browser micro-lint | `src/browser.js` `export lint(code)` <50 KB gz, <5 ms snippet; `vite build`; `worker.html` example; `defineConfig` minimal; honest README decision tree | **2–4 weeks** |

**Decision:** **Fix H0, ship `v1.1.0-teaching`, pause.** Then do 2 consumer interviews (Carlos persona). If someone says "we'd `import {lint}` tomorrow" → unpause H2→H3. Else **archive** with pride — a correct teaching repo beats a broken product claim.

*Canvas, 5-Whys, stakeholder map, validation experiments → [`docs/discovery.md`](./docs/discovery.md). Roadmap gates + NFRs → [`docs/roadmap.md`](./docs/roadmap.md).*

---

## 🛠️ Development

```bash
node --version   # ≥18.18 recommended (matches ESLint flat-config Node gate)
npm ci

# Demo (today)
node src/index.js --file target/error.js
node src/index.js -f target/error.js   # currently broken: alias vs short (B12) — use --file until H0

# After H0
npm test         # vitest --coverage  (today placeholder: "Error: no test specified")
npm run test:node  # node --test (alternative)
npm run coverage:check -- --branches 80

# Bench (H1+)
npm run bench    # vitest bench — traverse vs visitorKeys, <100 ms per 1k LOC

# Browser build (H3)
npm run build:browser  # vite build src/browser.js --outDir dist  (<50 KB gz target)
```

**Scripts to wire (H1):**

```json
{
  "scripts": {
    "test": "vitest run --coverage --reporter=verbose",
    "test:watch": "vitest",
    "test:node": "node --test --test-coverage test/**/*.test.js",
    "coverage:check": "c8 check-coverage --lines 80 --branches 80 --functions 80",
    "bench": "vitest bench"
  }
}
```

**Project layout:**

```
eslint-clone/
├── src/
│   ├── index.js                # CLI orchestrator (script with side effects today)
│   ├── syntaxTreeProcessor.js  # God class: traverse + 2 rules + mutation
│   └── reporter.js             # sort + chalk + astring + write
├── target/error.js             # 22 LOC fixture — workshop specimen
├── docs/
│   ├── README.md               # docs hub — start here
│   ├── getting-started.md      # 30-sec demo + CLI ref
│   ├── architecture.md         # Wilson — C4, data-flow, ADRs
│   ├── discovery.md            # Maria — market & decisions
│   ├── rules.md                # R01/R02 spec
│   ├── api.md                  # CLI vs lint(code)
│   ├── configuration.md        # no-config → flat proposal
│   ├── development.md          # contributor guide
│   ├── deployment.md           # CI/CD + Docker
│   ├── ux.md                   # CLI heuristics + WCAG
│   ├── testing.md              # Carla — 58 master cases
│   ├── roadmap.md              # H0→H3 gates
│   ├── adr/ADR-001..007.md     # 7 decisions
│   └── analysis/code-review.md + quality-report.md
├── .github/workflows/ci.yml    # 3-matrix Node (18/20/22)
├── .nvmrc / .node-version      # 22.17.0
├── Dockerfile                  # multi-stage 22-alpine
└── README.md                   # (this file)
```

*Full contributor guide → [`docs/development.md`](./docs/development.md). DevOps + release → [`docs/deployment.md`](./docs/deployment.md). Bugs fix order (13 steps) → [`docs/development.md` §4](./docs/development.md#4-the-15-bug-fix-sequence-do-in-order).*

---

## 📄 License & Sources

**License:** MIT · Author **Samuel Ricardo** — [`git+ssh://git@github.com/Samuel-Ricardo/eslint-clone.git`](https://github.com/Samuel-Ricardo/eslint-clone)

> **Honest position:** If you lint a repo, use **ESLint** (or **Oxlint + ESLint hybrid** for speed, or **Biome** for lint+format fusion). If you want to **learn how a linter works or embed a <50 KB snippet linter in a browser worker**, this clone — *after H0 fixes* — is for you.

### Sources (live fetch Aug 29 2026)

- ESLint Docs — Configuration Files `eslint.config.js` flat array: https://eslint.org/docs/latest/use/configure/configuration-files
- ESLint Docs — Architecture / Linter.verify / estraverse / languages: https://eslint.org/docs/latest/contribute/architecture/
- ESLint Docs — Custom Rules / fixable / meta.schema: https://eslint.org/docs/latest/extend/custom-rules
- ESLint Docs — Rules Reference: https://eslint.org/docs/latest/rules/
- ESLint Docs — Migrate to v9.x: https://eslint.org/docs/latest/use/migrate-to-9.0.0
- ESLint Blog — 2025 Year in Review (70.7M weekly, 2.96B total, v9 36M vs v8 26M): https://eslint.org/blog/2026/01/eslint-2025-year-review/
- npm — `eslint` 10.9.1, 160M weekly Aug 24 2026, 24.6k dependents: https://www.npmjs.com/package/eslint
- PkgPulse — Biome vs ESLint vs Oxlint May 14 2026 (134M / 106M / 8.8M / 6.7M): https://www.pkgpulse.com/guides/biome-vs-eslint-vs-oxlint-2026
- DevToolbox — ESLint vs Biome vs OxLint: Which Is Fastest in 2026? (14.2 s / 0.9 s / 0.31 s): https://devtoolbox.blog/eslint-vs-biome-vs-oxlint-fastest-javascript-linter-2026/
- npmtrends — `@biomejs/biome` vs `eslint` vs `oxlint` stars/issues: https://npmtrends.com/@biomejs/biome-vs-eslint-vs-oxlint

*Discovery method: Maria — 5 Whys, stakeholder map, value-gap matrix, and H0–H3 gated roadmap; cross-checked npm registry live vs blog vs independent benchmark to avoid hallucination.*

---

<p align="center"><em>Last rebuilt: 2026-08-29 · Supervisor: Avanade Method · 6 specialists party-mode · Economy OFF for beauty<br/>
<a href="./docs/README.md">📚 Docs Hub</a> · <a href="./docs/getting-started.md">🚀 Getting Started</a> · <a href="./docs/architecture.md">🏗️ Architecture</a> · <a href="./docs/roadmap.md">🗺️ Roadmap</a></em></p>
