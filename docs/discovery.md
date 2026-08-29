# Discovery Brief — eslint-clone vs. Real ESLint (2025-2026)

> **Analyst:** Maria 🔍 · Business Analyst & Discovery Expert — Avanade Method C.O.D.E.  
> **Date:** 2026-08-29 · **Status:** DRAFT for Stakeholder Review · **Version:** 1.0  
> **Scope:** `C:\Users\Desktop\Desktop\Projects\js\vanilla\eslint-clone` — 238 LOC, 3 deps (`espree@10.0.1`, `astring@1.8.6`, `chalk@5.3.0`), Node `25.4.0`, ESM  
> **Inputs:** Wilson Architecture Analysis (`docs/architecture.md`), Tiago Code Review (`docs/analysis/code-review.md`), Carla QA Report (`docs/analysis/quality-report.md` + `docs/testing.md`), Live Web Research (Aug 2026) — ESLint flat-config docs, blog, npm, Biome/Oxlint benchmarks  
> **Principle:** *Perguntas antes de suposições · Contexto é rei · Requisitos claros · Dados verificáveis*

---

## Table of Contents

1. [Executive Summary — One Page](#1-executive-summary--one-page)
2. [Problem Framing — The 5 Whys](#2-problem-framing--the-5-whys)
3. [Goals, Non-Goals & Success Criteria](#3-goals-non-goals--success-criteria)
4. [Target Audiences, Stakeholders & Personas](#4-target-audiences-stakeholders--personas)
5. [Real ESLint (2025-2026) — Ground Truth](#5-real-eslint-20252026--ground-truth)
6. [Value-Proposition Gap — Clone vs. Real (Quantified)](#6-value-proposition-gap--clone-vs-real-quantified)
7. [Competitive Landscape — Adoption, Performance, Strategy](#7-competitive-landscape--adoption-performance-strategy)
8. [Where the Minimal Clone *Does* Make Sense — Validated Use Cases](#8-where-the-minimal-clone-does-make-sense--validated-use-cases)
9. [Differentiation — How Not to Lose to a Giant](#9-differentiation--how-not-to-lose-to-a-giant)
10. [Discovery Brief Canvas (Problem · Goals · Non-Goals · Competitors · Differentiation · Risks)](#10-discovery-brief-canvas)
11. [Risk Register & Strategic Bets](#11-risk-register--strategic-bets)
12. [Roadmap — From Educational Toy → Viable Niche Product (3 Horizons)](#12-roadmap--from-educational-toy--viable-niche-product-3-horizons)
13. [Validation Plan — What We Must Prove Before Investing](#13-validation-plan--what-we-must-prove-before-investing)
14. [Decision Matrix — Build / Borrow / Abandon](#14-decision-matrix--build--borrow--abandon)
15. [Appendices](#15-appendices)

---

## 1. Executive Summary — One Page

**What we have:** A *pedagogical linter shell* — 238 LOC that demonstrates **Parse → Traverse → Report → Generate** for **2 synthetic rules** (`single-quote` detection + `var`→`const`/`let` heuristic). It proves a developer can build an ESLint-like loop without a framework.

**What it is not (today):** Not a linter. Ground-truth QA (Carla, Wilson, Tiago) shows **0/10 fixes applied on its own fixture** (`target/error.js` → `error.linted.js`); the `var→const/let` path is dead (hook casing bug `variableDeclaration` vs `VariableDeclaration`), quote fixes are report-only (`astring` regenerates `"`), comments are stripped, and 4 crash paths exist. Test coverage is **0%**, CI is absent, exit codes always `0` (cannot gate CI).

**What Real ESLint is (2025-2026):** The ecosystem default — **>70M weekly downloads in Dec 2025 (+65% YoY), 2.96B downloads in 2025 alone; ~160M weekly Aug 2026 per npm; 24.6k dependents; v9.x flat-config default, `eslint.config.js`, ~120 active core rules + hundreds via `typescript-eslint`/plugins, transactional `SourceCodeFixer`, pluggable parsers/language plugins, >2k contributors, 13 years of hardening.** The floor for "competing" is 100× the scope of the clone.

**The strategic gap:**

| Dimension | Clone | Real ESLint | Gap Factor |
|-----------|-------|-------------|------------|
| **Rules** | 2 (1 half-working) | 120+ core + 330 (Biome) / 480 (Oxlint ported) + unlimited plugins | **60–240×** |
| **Autofix** | Mutates `node.kind` in-place, single pass, lossy | `fixer.replaceText(range→text)` transactional, 10-pass `verifyAndFix()`, suggestions, `--fix-dry-run` | No parity |
| **Config** | None | `eslint.config.js` — `files/ignores/extends/language/plugins/rules/settings` per object, cascading | Infinite |
| **Performance** | O(n) DFS `for..in` wasteful, sync I/O, 1 file only | 14.2 s / 180 kLOC; Biome 0.9 s; **Oxlint 0.31 s (50× faster than ESLint)** | Not competitive for perf claim until Rust |
| **Adoption** | 0 public downloads | 160 M weekly vs Biome 8.8 M vs Oxlint 6.7 M (May 2026) | Adoption moat |
| **Reliability** | 0% branches covered, P0 bugs | 10k+ `RuleTester` cases, fuzz, exit 0/1/2 contract | Unshippable |

**Where the clone *is* valuable:** **Education (workshop / interview / compiler-principles demo), embedded zero-config micro-lint inside a product bundler/REPL, and as a spec for a <50 KB "eslint-lite"** — *not* as an ESLint replacement.

**Recommendation (Horizon decision):** **DO NOT polish the clone into a general linter** (you will lose to ESLint/Biome/Oxlint on every axis). **Two viable paths remain:**

- **Path A — Educational Toy (1–2 days fix, then freeze):** Fix P0 bugs, add 30-test harness + snapshot, publish as `eslint-clone — learn how a linter works` with explicit `NOT FOR PRODUCTION` guard. Effort: ~2 days. ROI: portfolio/teaching artifact.
- **Path B — Viable Niche: `microlint` (4–6 weeks):** Reframe as **ultra-tiny, zero-deps-except-parser, single-pass, embeddable linter for `no-var + single-quote` (+ `semi`) with `--fix` that runs in <5 ms in browser/edge** — a use case ESLint cannot serve (too heavy). Effort: 1 sprint to decouple + 1 sprint to embed + docs. ROI only if stakeholder can name a *paying* embedded consumer.

This brief justifies both and forces the stakeholder to pick before any further code.

---

## 2. Problem Framing — The 5 Whys

Maria protocol: ask *why* until the surface request gives way to the real need.

### Surface Request

> "Build an ESLint clone in vanilla JS that enforces single-quote and `const`/`let`."

### Why-Chain

| # | Question | Honest Answer (from code, commits, docs) | Implication |
|---|----------|-------------------------------------------|-------------|
| **Why 1** | *Why clone ESLint at all?* | To prove we understand AST → traversal → rule → fixer — a learning milestone. 16 commits in `main` show feature-by-feature growth (`handleLiteral` → `handleDeclarations` → `traverse` → `report`). No issue tracker, no user research. | **Motivation is educational**, not market pull. |
| **Why 2** | *Why only `single-quote` + `var`→`const`/`let`?* | They are the two simplest *visible* ESLint rules — string `raw.includes('"')` + `node.kind` mutation — teachable in 30 min. Real ESLint's 120+ rules include `no-unused-vars` (needs scope), `no-floating-promises` (needs types) — an order of magnitude harder. | **Scope was constrained to what is easy to demo**, not what users value most. Users rank `no-unused-vars`, `no-console`, `import`, `typescript-eslint` far above `quotes`. |
| **Why 3** | *Why would anyone use this instead of ESLint?* | Today, no one would. ESLint is free, `npm i -D eslint`, `npx eslint .` works; this clone has no `eslintrc`, no plugins, no `--fix` flag, no glob, crashes on bad input, and "fixes" 0/10 cases. The only *why* that survives data is: *because ESLint is too heavy/slow to embed in a REPL, playground, or coding-exercise runner*. | **Real user pain is weight/speed/embed, not rule coverage.** |
| **Why 4** | *Why does weight/speed matter?* | 2025 benchmarks: **ESLint 9 = 14.2 s on 180 kLOC; Biome = 0.9 s; Oxlint (Rust) = 0.31 s** — Rust wins 50×. Teams already solve speed by adding Oxlint *in front* of ESLint (Oxlint 90% fast pass + ESLint only for type-aware rules → 14.2 s → 4.8 s). A JS clone cannot win on raw speed vs Rust; it can win on **bundle size + no native binary + browser embed**. | **Differentiation cannot be "faster than ESLint in Node"** — Rust has won that category. It must be "runnable in browser/worker with zero install". |
| **Why 5** | *Why does browser/embed matter to our stakeholder?* | Unknown — stakeholder never stated target consumer. If the consumer is a **bootcamp platform, interview runner, or design-system playground** that needs to lint student snippets in <5 ms without shipping 5 MB of ESLint + parsers, a 50 KB microlint has value. If the consumer is a **product team linting a monorepo**, value = 0 (use ESLint/Oxlint). | **The clone's viability hinges on a single stakeholder answer: who will import this as a *library* vs. run it as a *CLI*?** |

### Root Problem Statement (after 5 Whys)

> **As a stakeholder, we have not yet defined a linting job that ESLint, Biome, or Oxlint already do cheaper and better; shipping a sub-par reimplementation without fixing P0 correctness and without naming an embed/bundle niche will destroy trust (false "fixed" UX) while teaching the wrong lesson (that linters are trivial).**

### What We Must Validate (*Context is King*)

Before any investment, answer with evidence:

1. **Who** will import `eslint-clone` as a library (not a CLI)?
2. **What** single rule set (<5 rules) would make their product measurably better?
3. **Why** can't they use `eslint-linter-browserify` or `oxlint --format json` instead?
4. **When** is 5 ms in-browser worth sacrificing 240× rule coverage?
5. **How** will we prove `fixed = lint(lint(code).fixed)` idempotent and comment-preserving?

If no stakeholder can answer 1–3 with a named consumer → **freeze as educational toy** is the correct call.

---

## 3. Goals, Non-Goals & Success Criteria

### 3.1 Goals (if we pursue Path B — Niche)

| # | Goal | Measurable Outcome | Why Now? |
|---|------|--------------------|----------|
| **G1** | **Correctness over new rules** | `target/error.js` → 10/10 fixes, `npm test` green, `error.linted.js` snapshot stable across Node 18/20/22/25 × ubuntu/windows | Fixes trust gap; without it all else is theater |
| **G2** | **Embeddability** | `import { lint } from "eslint-clone"` works in Node + browser (`vite`/`esm`), bundle <50 KB gz, <5 ms for 1 kLOC snippet | Only moat vs Rust/ESLint (too heavy for browser) |
| **G3** | **Idempotent, loss-less fix** | `lint(fixed).errors === 0` + comments preserved + `espree → astring` round-trip does not introduce `SyntaxError` (property test 200 runs) | Required for any IDE/autosave use |
| **G4** | **Teaching artifact** | `docs/architecture.md` + `docs/discovery.md` linked from `README`, 10-min workshop path (`target/error.js` before/after) | Leverages sunk educational value |

### 3.2 Non-Goals (explicitly *out* for first horizon)

| Non-Goal | Reason | Instead Use |
|----------|--------|-------------|
| **100+ rule parity with ESLint** | 240× effort, no unique value; ESLint/Biome/Oxlint already cover. Clone would always be weaker. | Recommend `eslint` or `oxlint` for monorepo |
| **Type-aware rules (`no-floating-promises`, `strict-boolean-expressions`)** | Needs TypeScript type checker; clone has no `tsc` integration; even Biome/Oxlint don't fully cover these in 2026 | ESLint + `typescript-eslint` |
| **JSX/TS parser abstraction** | `espree` already handles JS; adding `@typescript-eslint/parser` / `@babel/parser` doubles parser surface before rule model proven | Stay `espree` + `ecmaVersion:latest`, document JS-only limit |
| **Daemon/cache/watch** | Complexity of language server before core proven; Oxlint/Biome already 50× faster via Rust | `eslint --cache` if needed |
| **Winning raw Node perf vs Rust** | Impossible in JS; claim would be disproved by first benchmark | Win on bundle/embed, not Node throughput |

### 3.3 Success Criteria / Quality Gates (Avance DoD aligned)

| Gate | Threshold | Current | Required To Ship |
|------|-----------|---------|------------------|
| **AC met** | All 2 (or declared N) rule families report + fix + idempotent | 0/2 fully met (quotes report-only, var dead) | 10/10 fixes, snapshot, proof |
| **Branch coverage** | ≥80% branches | 0% (placeholder `npm test` → `exit 1`) | `vitest --coverage` ≥80% |
| **CI** | GH Actions 18/20/22/25 × ubuntu/windows green | none | badge passing |
| **Mutation** | ≥70% killed (stryker) | n/a | P0 mutants B02/B03 killed |
| **Perf** | <100 ms per 1 kLOC, <5 ms browser snippet | unmeasured, sync I/O, recursion risk | `vitest bench` |
| **DX** | `npx eslint-clone --help` + `--fix` + exit 0/1/2 contract | no `--help`, always exit 0 | parity with ESLint CLI contract |
| **Docs** | `README` features/setup/limits + `docs/testing.md` + `CHANGELOG` | `README` 2 lines | linked, workshop path |

*No exception without stakeholder sign-off — per `story-dod-checklist.md` this story is **REJECT — DO NOT MERGE** today.*

---

## 4. Target Audiences, Stakeholders & Personas

### 4.1 Stakeholder Map

| Stakeholder | Interest | Influence | Need from Discovery | Risk if Ignored |
|-------------|----------|-----------|---------------------|-----------------|
| **Stakeholder / PO** (Samuel Ricardo / decision maker) | Defines niche vs toy choice, budget for 2–6 weeks | High | Clear Build/Borrow/Abandon recommendation with cost | Sunk-cost fallacy: polishing clone that nobody needs |
| **End Learner** — JS beginner doing AST workshop | Wants to see *how* a linter works, not to lint production code | Medium | <10-min runnable example, before/after file, readable 147 LOC `_Processor` | If broken "fixed" claim ships, learner learns lint is magic/lying |
| **Hiring Manager / Reviewer** — evaluating candidate portfolio | Wants proof of *trade-offs explicit* + testing discipline, not LOC count | High | `docs/architecture.md` + P0 fix diff + coverage badge | Rejects candidate for shipping false-positive UX |
| **Platform Engineer** — bootcamp/interview REPL (hypothetical niche consumer) | Needs <5 ms browser lint for student snippets, no native binary, tiny bundle | **High if exists, else none** | `import { lint }` browser ESM, <50 KB, no `fs` dependency, 3-rule limit | If this persona is imaginary, Path B has no market |
| **OSS Consumer** — team considering `eslint-clone` vs `eslint` | Wants `eslint` for free with 240× rules; will compare npm trends | Low (won't pick clone) | Honest `README` comparison table + "use ESLint instead if..." guidance | Bad comparison table → credibility loss |

### 4.2 Persona — Primary (Validated)

#### Persona 1 — **Ana, 24, Bootcamp Student** (Education — *PROVEN FIT*)

- **Job:** Learns `let/const`, quotes, scope in first JS month.
- **Pain:** ESLint config is overwhelming (`eslint.config.js` extends, parserOptions, env, globals). Wants to see *one file* → *one rule* → *one fix* live in browser.
- **Goal in our product:** Open `target/error.js` in `target/*.js`, run `node src/index.js --file target/error.js`, see sorted `Error: use single quotes ... target/error.js:1:9` + diff `var → const` in generated `error.linted.js`.
- **Success:** "Aha — linting is just AST walking!"
- **Why clone fits:** Single file, no config, 3 deps, readable `SyntaxTreeProcessor` — better teacher than 200-rule ESLint.

#### Persona 2 — **Carlos, 33, Platform Eng @ CodeRunner** (Embed — *HYPOTHESIZED, NEEDS VALIDATION*)

- **Job:** Ships a browser coding challenge where 10k submissions/day are linted in a Cloudflare Worker.
- **Pain:** `eslint` bundle is ~5 MB + needs `fs`, can't run in edge without shims. `oxlint` is a native binary, can't run in browser. Needs *tiny JS linter* for 3 rules (`no-var`, `quotes`, `semi`) to give instant hints.
- **Goal:** `import { lint } from "eslint-clone/browser"` — synchronous, <5 ms, no `fs`, `astring` optional, returns `{ errors, fixed }`.
- **Success:** Challenge UI shows red squiggles for `"hello"` vs `'hello'` without round-trip to server.
- **Validation question (must ask):** *"Carlos, would you pay (in effort) to maintain a fork for 3 rules, or would you shim `eslint` via `eslint4b` (eslint for browser) and ignore bundle size?"* If answer is "shim ESLint" → persona invalid, Path B collapses.

#### Persona 3 — **Roberto, 40, Tech Lead Monorepo (15 k files)** (Anti-persona — *WILL CHOOSE COMPETITOR*)

- **Job:** Lints monorepo on CI for 180 kLOC app + 520 kLOC legacy.
- **Pain:** CI lint is 47 s with ESLint 9. Wants faster gate.
- **Goal:** Drop-in replacement that keeps `typescript-eslint` type-aware rules (`no-floating-promises` 47 unique issues on Repo A).
- **Why clone fails:** Even fixed, clone has 0 of those 47 issues, no TS, no `import` plugin, no `extends`. Benchmarks prove **Oxlint 50× faster (0.31 s vs 14.2 s)** already solves his perf pain while keeping 480 rules. Clone cannot compete on speed (JS) nor coverage (2 rules). Honest guidance: tell Roberto to use **Oxlint + ESLint type-aware pass**.

**Contextualization:** Per Avance discovery, **Ana is proven, Roberto is lost, Carlos is the only bet for Path B** — and Carlos is hypothetical until a stakeholder names him.

---

## 5. Real ESLint (2025-2026) — Ground Truth

> All data from live web fetch Aug 29, 2026 + npm registry + ESLint blog. Dates pinned — LLMs hallucinate on version lore. Citations inline.

### 5.1 Adoption & Ecosystem Health (Data-Driven)

| Metric | Value | Date / Source |
|--------|-------|---------------|
| **Weekly npm downloads** | **70,713,031** (+65% YoY from 42.7 M Jan 2025); **>160M weekly** Aug 2026 rolling window | ESLint 2025 Year Review (blog 2026-01-16) + `npmjs.com/package/eslint` Aug 24 2026 [1](https://eslint.org/blog/2026/01/eslint-2025-year-review/) [2](https://www.npmjs.com/package/eslint) |
| **Total downloads 2025** | **2,964,923,725** | ESLint Year Review [1](https://eslint.org/blog/2026/01/eslint-2025-year-review/) |
| **v9.x share** | **>36M weekly**, >50% of total (v8.x still 26M) — ecosystem mid-migration | Year Review |
| **May 2026 snapshot (independent)** | ESLint **~134M**, `@typescript-eslint/eslint-plugin` **~106M**, Biome **~8.8M**, Oxlint **~6.7M** weekly (May 8–14, `pkgpulse.com` via npm API) | [PkgPulse Biome vs ESLint vs Oxlint 2026](https://www.pkgpulse.com/guides/biome-vs-eslint-vs-oxlint-2026) |
| **npm trends cross-check** | ESLint **27.5k stars, 107 issues**, Biome **25.4k**, Oxlint **21.9k** — healthy OSS | `npmtrends.com/@biomejs/biome-vs-eslint-vs-oxlint` |
| **Dependents** | **24,670** packages depend on `eslint` | npm registry |
| **Release cadence** | **Every 2 weeks (Sat)**, now **v10.9.1** (Aug 2026) — flat-config only | npm 10.9.1 Aug 24 2026 |
| **Age** | Created **2013-07-04** (13 years) — hard to displace incumbent | npm |

**Interpretation:** ESLint is **not declining** — it is *accelerating* (+65% YoY) despite Rust competitors. The 2.96B annual downloads vs Biome 8.8M / Oxlint 6.7M shows **150–20× moat** in weekly installs. Any "replace ESLint" story that ignores this base is fantasy.

### 5.2 Architecture (What a Clone Re-implements — Poorly)

From `eslint.org/docs/latest/contribute/architecture` + `configuration-files` + `custom-rules`:

```
┌─────────────────────────────────────────────────────────────────┐
│                    Real ESLint Layered Core                      │
│                                                                 │
│  CLI (yargs, glob, --cache, --fix, --fix-dry-run, --quiet)      │
│    │                                                            │
│  ESLint class (FlatESLint = ESLint in v9)                       │
│    ├─ Config loader (eslint.config.js array of objects)         │
│    ├─ Parser adapter (espree default, @babel/parser, TS, etc.) │
│    ├─ SourceCode (text + AST + tokens + comments + scope)      │
│    ├─ Linter.verify(text, config) ─┐                           │
│    │     │ espree → AST (loc + range)                           │
│    │     ├─ eslint-scope.analyze(ast, visitorKeys) → ScopeMgr  │
│    │     ├─ estraverse (visitorKeys table) enter/exit events    │
│    │     ├─ Rule[] registry: rule.create(context) → Visitor     │
│    │     │     → context.report({node,message,fix(fixer)})      │
│    │     └─ SourceCodeFixer collects {range,text} edits         │
│    │            └─ transactional, sorted, conflict-free,       │
│    │               verifyAndFix() loops ≤10 passes              │
│    ├─ Formatters (stylish, json, junit — pluggable)            │
│    └─ Processors (e.g., markdown)                              │
│                                                                 │
│  Public API: Linter, ESLint, RuleTester, SourceCode            │
└─────────────────────────────────────────────────────────────────┘

Clone monolith:
CLI (parseArgs, fs.readFileSync, espree hard-coded)
  └─ SyntaxTreeProcessor: traverse (for..in hand-rolled, buggy) + 2 rule privates + direct node.kind= mutation
       └─ Reporter: chalk + astring.generate (lossy) + console + fs.writeFileSync
Gap: 100 LOC vs ~20k+ LOC; all seams collapsed.
```

**Key architectural contracts the clone violates (and must learn from):**

| Contract | Real ESLint | Clone (today) | Impact |
|----------|-------------|---------------|--------|
| **Parser abstraction** | `parser: "espree" \| "@typescript-eslint/parser"` option per file; `language: "js/js"` + `languageOptions: {ecmaVersion, sourceType, globals, parser}` | Hard-coded `espree.parse(code,{ecmaVersion:2024, loc:true, sourceType:"module"})` in `index.js` | Cannot handle JSX/TS; no `range/tokens/comments` → no fixer ranges, comments lost |
| **Scope** | `eslint-scope` → `ScopeManager` tracks `var` hoisting, shadowing, `let/const` TDZ; `var a` inside function ≠ global `var a` | `Map<string, {kind,stage,node}>` keyed by identifier name — shadowing collides | `function f(){var x} var x` conflated |
| **Visitor** | `eslint-visitor-keys` table: `VisitorKeys[VariableDeclaration]=["declarations"]` etc.; not `for..in` over `loc` | `for (key in node) if(typeof node[key]==="object") traverse(node[key])` — visits `loc`, `range`, `__proto__` pollution | 2× wasted nodes, DoS, prototype surface |
| **Rule** | `Rule = { meta:{type,docs,schema,fixable:"code"|"whitespace", languages}, create(context){ return {VariableDeclaration(node){}} }}` ; severity `off/warn/error`; config `rules: {"prefer-const":[ "error"]}` | No interface; private `#handleLiteral`, `#handleVariableDeclaration`, `#handleExpressionStatement` ; no severity; no options | Adding a rule requires opening God class |
| **Report/Fix separation** | `context.report({node, messageId, fix:fixer=>fixer.replaceText(node,"const")})` → `SourceCodeFixer` collects `fix` objects; `fix` is optional, transactional, idempotent | Direct `node.kind="const"` mutation during traversal; `storeError` + `node.kind=` adjacent | `a,b` shared ref mutates both; asserting `errors.length === fixes.length` impossible |
| **Fixer** | `fixer.replaceText(range,text)`, `insertTextAfter`, `remove` → sorted edits, overlap detection, `FixTracker` | None; `astring.generate(ast)` reprints entire file (lossy: quotes→`"`, comments gone) | Report vs fix diverge; never idempotent |
| **Config** | `eslint.config.js` = `export default [ {files:["**/*.js"], ignores:[], languageOptions:{ecmaVersion:latest,sourceType:"module"}, plugins:{}, rules:{}, settings:{}} ]` — array, cascading, `extends` helper `defineConfig` | No config; one `target/error.js` hard-wired; no `ignores`; no `extends`; no CLI glob | Every consumer needs fork to change behavior |
| **CLI** | `eslint . --ext .js,.ts --fix --cache --format json -c eslint.config.js` glob, ignore, cache, `--fix-dry-run`, `--quiet` | `node src/index.js --file <path>` one file, no help, exit 0 even with errors, `-f` alias broken (`alias` vs `short`) | Cannot be CI gate until exit codes fixed |

### 5.3 Features & Rule Taxonomy (2025-2026)

From `eslint.org/docs/latest/rules/`:

| Category | Example Rules | Fixable | Recommended | Notes |
|----------|---------------|---------|-------------|-------|
| **Possible Problems** | `no-const-assign` ✅, `no-debugger` ✅, `no-duplicate-imports`, `no-unused-vars` ✅, `no-fallthrough`, `array-callback-return` | Some | Yes (62+ recommended) | Clone touches only *style* — misses high-value problem rules |
| **Suggestions** | `prefer-const` ✅🔧 , `no-var` 🔧 , `eqeqeq` , `curly` , `quotes` 🔧 (`"double"|"single"|"backtick", avoidEscape`) | Many | — | Clone's `prefer-const/let` approximates `prefer-const` (10% of `no-var`+`prefer-const`) |
| **Layout & Formatting** | `semi` 🔧 , `comma-dangle`, `indent` (frozen ❄️), `quotes`  | 🔧 | — | In 2025+ ESLint defers formatting to *formatters* (Prettier/Biome) — ESLint layout rules are **frozen** |
| **Deprecated** | `valid-jsdoc`, `require-jsdoc` → replaced by `eslint-plugin-jsdoc` | — | — | — |
| **Total active core** | **~120 active + 80+ deprecated + ESLint:recommended 62** | ~40% fixable 🔧 | 62 | Plugins (`typescript-eslint` +10k rules, `import`, `react-hooks`, `jsx-a11y`) get to 500+ effectively |

**Clone coverage math:**

- Clone synthetic `single-quote` = 1 option of `quotes` rule (real `quotes` has `["error","single",{"avoidEscape":true,"allowTemplateLiterals":true}]` schema) — *10% of one rule*.
- Clone `var→const/let` heuristic = 1/2 of `prefer-const` + `no-var`. Real `prefer-const` alone has 300+ tests covering destructuring, loops, shadowing — clone covers 0.
- **Total cloned conceptual surface: ~1.5/120 = 1.2% of core.**

### 5.4 Flat Config (v9 Default — 2025 Breaking Change)

*Why it matters:* The biggest ESLint change in 5 years; any "ESLint-compatible" claim must support it.

```js
// eslint.config.js  (new default in v9, eslintrc deprecated)
import js from "@eslint/js";
import globals from "globals";

export default [
  js.configs.recommended,                    // extends
  {
    files: ["**/*.js"],                     // globs per object
    ignores: ["dist/**"],                   // per-object ignores (also global)
    languageOptions: {
      ecmaVersion: "latest",               // vs clone hard-coded 2024
      sourceType: "module",                // "script" | "module" | "commonjs"
      globals: globals.browser,
      parser: espree,                       // pluggable
      parserOptions: { ecmaFeatures: { jsx:true } }
    },
    linterOptions: { reportUnusedDisableDirectives: true },
    plugins: { import, react },             // name → object
    rules: {
      "prefer-const": "error",
      "quotes": ["error","single",{avoidEscape:true}],
      "semi": ["error","always"]
    },
    settings: { react: { version:"19" } }
  },
  { // override for tests
    files: ["**/*.test.js"],
    languageOptions: { globals: globals.jest }
  }
];
```

Migration: `npx @eslint/migrate-config .eslintrc.json` → `eslint.config.js` + `ESLINT_USE_FLAT_CONFIG=false` escape hatch; requires Node `≥18.18`. Rule authors must migrate from function-style `module.exports = context => ({})` to `export default { meta, create}` and `RuleTester` is now `RuleTester` from `eslint`.

**Clone gap:** Zero config support. No `defineConfig` helper, no `files` globs, no `extends`. Hard to add without a `Rule` + `Linter.verify(text, config)` split.

### 5.5 Plugins & Custom Rules (Extensibility Contract)

From `eslint.org/docs/latest/extend/custom-rules`:

```js
// Real rule shape (simplified)
export default {
  meta: {
    type: "suggestion",
    docs: { description:"prefer const" },
    schema: [],                 // JSON schema for options
    fixable: "code",            // mandatory if fix()
    hasSuggestions: true
  },
  create(context){
    const sourceCode = context.sourceCode;
    const options = context.options; // merged over defaultOptions
    return {
      VariableDeclaration(node){
        if(node.kind==="var") context.report({
          node,
          messageId:"unexpectedVar",
          fix(fixer){ return fixer.replaceText(node, node.kind==="var"? "let": node.kind); }
        });
      }
    };
  }
}
// Plugin = { rules:{myRule}, configs:{recommended}, processors, languages }
```

**Clone gap:** No `context`, no `meta.fixable`, no `fixer` object, no `messageId`, no `schema` validation. Plugin loading would require first building the `Rule` interface (ADR-006).

### 5.6 Fixers & Suggestions (Correctness Contract)

- **Fix:** `meta.fixable = "code"|"whitespace"` + `context.report({fix(fixer){ return fixer.replaceText(range, text) }})` → `SourceCodeFixer.applyFixes(source, fixes)` sorts, overlaps rejected, loop `verifyAndFix()` up to 10 passes for chaining (`quotes` + `semi` both edit same token). Must not introduce `SyntaxError` (RuleTester verifies `output` is parseable).
- **Suggestion:** `hasSuggestions:true` + `suggest:[{desc, fix}]` — manual editor quick-fix, not `--fix` auto.
- **Clone:** Single pass, direct `node.kind=` mutation, then `astring.generate(ast)` whole-file regen — no range tracking, no suggestion, no multipass, not idempotent, lossy on quotes/comments. Latent bug: `astring` always emits `"` so even mutated `raw="'hi'"` is re-serialized as `"hi"` unless `raw` handling is bypassed (needs `recast` or custom `estree` codegen).

### 5.7 Performance (Benchmarks — 2025-2026)

| Linter | Repo A 180 kLOC | Repo B 520 kLOC | Repo C 14 kLOC | Issues Caught (Repo A) | Type-Aware (47 ESLint-only) |
|--------|----------------|-----------------|----------------|-------------------------|-----------------------------|
| **ESLint 9 flat+TS** | **14.2 s** | **47.8 s** | **2.1 s** | **287** (47 unique) | ✅ `no-floating-promises` etc. |
| **Biome 2.1** | **0.9 s** (15×) | **2.4 s** (20×) | **0.18 s** (11×) | 198 | Partial (v2+ direction) |
| **Oxlint 0.15 (Oxc/Rust)** | **0.31 s (45×)** | **0.94 s (51×)** | **0.09 s (23×)** | 174 | ❌ (roadmap, not 2026) |

*Source: `devtoolbox.blog — ESLint vs Biome vs OxLint: Which JS Linter Is Fastest in 2026` (median 5 runs, 12-core 36 GB, cache cleared).*

| Topline | Number | Source |
|---------|--------|--------|
| ESLint → Oxlint speedup constant | **~50×** every repo (parallel isolate per file) | DevToolbox |
| Oxlint then ESLint (hybrid) | **14.2 s → ~4.8 s** (Oxlint 90% fast pass + ESLint narrow type-aware) | Oxlint docs |
| Biome maintained recommendation | Single lint+format binary, 330 rules, JSON config, monorepo domains | Biome docs |

**Interpretation for clone:** A JS micro-linter cannot claim "faster than ESLint on disk" — Rust has cemented that category. The defensible perf story is **"faster *time-to-first-error* for 1 snippet in browser"** where cold startup of ESLint's config walk + `require` graph dominates but a <50 KB ESM can `espree.parse` in <1 ms.

---

## 6. Value-Proposition Gap — Clone vs Real (Quantified)

### 6.1 Feature-Level Comparison Matrix

| Dimension | Real ESLint (v9) | `eslint-clone` | Gap Class | User Impact |
|-----------|------------------|----------------|-----------|-------------|
| **Parser** | `espree` default + any `parser:` (`@babel/parser`, `@typescript-eslint/parser`, custom `parseForESLint`) per file | Hard-coded `espree@10` `ecmaVersion:2024` `loc:true` only; no `range/tokens/comments` | **Arch** | No TS/JSX; no fixer `range`; comments stripped |
| **AST & Scope** | `eslint-scope` → `ScopeManager` handles hoisting, block vs function scope, `let/const` TDZ, import bindings | `Map<string, meta>` flat map; `var` shadowing collides; `let/const` ignored; no scope chain | **Correctness P0** | `var`→`let` false positives on shadowing |
| **Rule Model** | `Rule {meta, create(context)}` → `Visitor` `{ "VariableDeclaration"(node){} }` + `context.report({node, messageId, fix})` + severity `off/warn/error` + `schema` validation | Private `#handleLiteral`, `#handleVariableDeclaration`, `#handleExpressionStatement` + `Map` + direct `node.kind=` mutation | **Maintainability P0** | Cannot add rule without editing God class |
| **Rules (core)** | ~120 active + `eslint:recommended` 62 + frozen layout; `quotes`, `prefer-const`, `no-var`, `no-unused-vars`, `eqeqeq`, `curly`, `semi`, etc. | **2 synthetic: `single-quote` (report-only) + `prefer-const/let` over `var` (dead via bug)** — 1.2% coverage | **Value P0** | Solves 0 of top 5 user-requested rules |
| **Autofix** | `fixer.replaceText(range,text)` transactional; overlap detection; `verifyAndFix` ≤10 passes; suggestions manual | Direct `node.kind="const"` mutation; `astring.generate` whole-file (lossy); single pass; shows "fixed" when 0 fixed | **UX P0** | Idempotency fails; comments lost; quotes never fixed |
| **Suggestions** | `hasSuggestions:true` → editor lightbulb, not `--fix` | None | Gap | IDE parity delusion |
| **Config** | `eslint.config.js` array; `files/ignores/extends/language/plugins/rules/settings` per object; `defineConfig` helper; migration codemods | None | Gap | Every team must fork |
| **Plugins** | `plugins:{react:{rules}}` + `languages` API (v9 langs `js/js`, `markdown/gfm` etc.) | None (ADR-006 intentionally cut) | Scope cut | Cannot cover `import`, `react-hooks`, `jsx-a11y` (480 Oxlint rules now ported) |
| **Ignore** | `ignores: ["dist/**"]` per object + `.eslintignore`/`.gitignore` + `--no-ignore` | None | DX | Lints `node_modules` if glob added |
| **Formatter** | Pluggable: `stylish`, `json`, `junit`, custom `formatter:` | Hard-coded `chalk.red/gray` + `console.error` per error; `console.log` summary | DX | No CI-junit, no `json` for tooling |
| **Processor** | Markdown, Vue SFC etc. preprocessors | None | Gap | — |
| **CLI** | `eslint . --ext .js,.ts --fix --cache --format json --quiet --max-warnings 0` + cache (mtime hash) | `node src/index.js --file <path>` one file; `-f` alias broken; no `--help/--version`; exit 0 always | **Reliability P0** | Cannot gate CI; Unix `npx` needs shebang |
| **API** | `new Linter().verify(code, config)` / `new ESLint().lintFiles()` both file I/O-free and `console`-free | No export; `index.js` side-effect on import; not import-safe | **Embed** | Cannot `import {lint} from "eslint-clone"` in browser/test |
| **Testing** | `RuleTester` (`valid:[{code}]` `invalid:[{code, errors, output}]`) — 10k+ cases; fuzz | `npm test` = `exit 1` placeholder; 0% branches | **Process P0** | No regression safety net |
| **Distribution** | `eslint` bin + `require("eslint")` API + CDN via `eslint4b` | `bin: eslint-clone → src/index.js` without shebang; ESM-only `chalk@5` forces Node ≥16 | Distro | Windows `C:\` colon breaks sort; Unix needs `chmod +x` |
| **LOC / Dependencies** | ~20k+ LOC, ~10 deps + parser deps; 13y maturity | 238 LOC, 3 deps (2 parser-related transitive) | Trade-off | Clone's asset is *simplicity*, not power |
| **Observability** | `--debug`, `TIMING=1`, code paths precalculated, `eslint --print-config` | None; stack traces on crash leak `espree` internals | Ops | — |

### 6.2 Economic / Cost-of-Ownership Gap

| Cost | ESLint | Clone (today) | Who Pays |
|------|--------|----------------|----------|
| **Author rule cost** | `RuleTester` 5 lines → regression safe | Edit God class + hand traverse + risk shared-ref bug | Every new contributor |
| **Debug cost** | `context.report` precise `loc` + `SourceCode.getText(node)` + `RuleTester` diffs | `Map` location conflates `a,b` shared node; Windows `C:\:` mis-parse | Learner confusion |
| **CI cost** | `--cache` hashes file mtimes → 47 s → cached incremental | Always full traverse + sync I/O block | Monorepo CI — ESLint Cache or Oxlint cheaper |
| **Onboarding cost** | `npx @eslint/create-config` scaffolds | Docs: `README` 2 lines, no `--help` | New dev must read 147 LOC source |
| **Maintenance cost** | 2-week releases, codemods (eslintrc→flat) | P0 bug backlog 3 critical + 12 high; debt unchecked | Stakeholder owning fork |

**Bottom line:** Cloning 1.2% of the rule surface buys 0% of the ecosystem moat, but inherits 100% of linter-expected contracts (exit codes, formatter, config, fixer). Failing any contract shatters trust more than having no linter.

---

## 7. Competitive Landscape — Adoption, Performance, Strategy

### 7.1 Adoption Pyramid (Weekly npm downloads, May 8–14 2026 window)

```
        ESLint 134M ─┬─ 95.8% dominance
                     │  @typescript-eslint/eslint-plugin 106M (79% attach rate)
                     │
        Biome 8.8M   ─┼─ 6.3% of ESLint
        Oxlint 6.7M  ─┴─ 4.8% of ESLint
                     │  (200–250× growth 2024→2026, but still niche)
        eslint-clone 0
```

End-2025 baseline (ESLint blog): **70.7M weekly Dec 31 2025** → **160M weekly Aug 2026** (npm registry `eslint` 160418285 weekly Aug 24) — growth +126% over ESLint's own Dec baseline (different counting windows; conservative claim remains **+65% YoY on blog's consistent window**). Either lens: **not declining**.

**Year in review trajectory table (blog):**

| Milestone | Weekly | Delta |
|-----------|--------|-------|
| Jan 1 2025 | 42,717,190 | — |
| Dec 31 2025 | 70,713,031 | +27.9 M (+65%) |
| Aug 24 2026 (npm live) | 160,418,285 | — (rolling; equates ~134M in pkgpulse May window) |

### 7.2 Matrix — Capabilities vs Strategy (2026)

| Dimension | **ESLint 10** (incumbent) | **Biome 2.x** (Swiss Army) | **Oxlint 1.x (Oxc)** (Scalpel) | **eslint-clone** (Micro) |
|-----------|---------------------------|----------------------------|---------------------------------|--------------------------|
| **Primary role** | Pluggable linter + plugin ecosystem | Linter + formatter (single tool lint+format+import sort) | Fast lint-only pass (480 rules ported from ESLint+plugins) | Toy / embed micro-lint |
| **Engine** | JS (`espree`/`acorn`) | Rust (parser) + JS wrapper | **Rust (Oxc)** — parallel isolate | JS (`espree`+`astring`) |
| **Perf (180 kLOC)** | 14.2 s | 0.9 s (15×) | **0.31 s (45×)** | ~0.02 s for 1 file* but 1 file only |
| **Rule coverage** | 120+ core + ∞ plugins | ~330 rules + import sorter + formatter | **~480** ported (`eslint:recommended` + `react-hooks` + `jsx-a11y` + `import`) | **2 synthetic** |
| **Type-aware** | ✅ yes (`typescript-eslint` 106M attach) | **v2+ direction** (aspires) | ❌ not 2026 | ❌ |
| **Format** | ❌ (paired Prettier) | **✅ built-in** (Prettier replacement) | ❌ (paired Prettier/Biome) | Lossy via `astring` (comments/quotes) |
| **Custom JS rule** | ✅ `defineRule` in JS | ❌ | ❌ (cannot plugin JS; roadmap) | ❌ (not even rule interface) |
| **Config** | `eslint.config.js` flat array (v9) | `biome.json` single | Zero-config binary → optional `.oxlintrc.json` | None |
| **Bundle (browser)** | ~5 MB + `fs` shims (`eslint4b`) | ~? (substantial) | Native binary, not browser | **~50 KB target** (only `espree` AST) |
| **Best migration** | *Keep* — gate for type-aware | **Replace ESLint+Prettier** after audit (330 rule gap audit) | **Add before ESLint** → reduce ESLint to type-aware only (14.2 → 4.8 s hybrid) | **Do not migrate** — embed for snippets only |
| **When to pick** | Monorepo, custom rules, type-aware | Greenfield single-tool | CI speed without reformatting | Teaching / snippet embed |

* *Clone perf estimate synthetic; no bench. Single-file parse <1 ms is real, but throughput for repo is not its use case.*

### 7.3 Strategic Forces (Why Each Competitor Wins Differently)

- **ESLint moat = ecosystem lock-in.** 62 recommended rules are table stakes; the next 400 are `typescript-eslint`, `import`, `react-hooks`, `jsx-a11y` — each plugin has 5–10 years of edge-case tests. Re-implementing any single plugin doubles clone scope. Network effect: StackOverflow answer = `eslint rule X`; no answer for microlint.

- **Biome strategy = consolidate.** One `biome.json`, one `biome check --write` that both lints and formats. Teams migrating from `eslint + prettier + import-sorter` reduce 3 tools → 1. Traction 8.8M weekly shows greenfield teams adopt it first. Threat to ESLint is not speed but *simplicity*.

- **Oxlint strategy = augment then replace.** Zero-config binary, `oxlint` 50× speed, then `oxlint + eslint (type-aware only)` hybrid. Docs position: Oxlint handles 90% fast rules, ESLint retains 47 unique type-aware diagnostics (Repo A). CI saving is real money (14.2 s → 4.8 s). Oxlint deliberately *does not* format or support JS plugins — narrow scalpel beats Swiss Army on speed.

- **Clone wedge (if any) = embed.** Neither Biome nor Oxlint ships a <50 KB browser ESM with no native binary that can lint a snippet inside a Worker. That is the only category where the clone's JS + `espree` (already pure JS) is an advantage. If no stakeholder needs that, the clone has no wedge.

---

## 8. Where the Minimal Clone *Does* Make Sense — Validated Use Cases

> Maria filter: *use cases must be usable despite 2-rule, JS-only, no-config limits*.

| # | Use Case | Who Benefits | Why Clone Wins vs ESLint/Biome/Oxlint | Fit Today (Gaps) | Recommendation |
|---|----------|--------------|----------------------------------------|------------------|----------------|
| **U1** | **Education — AST Workshop / Compiler Principle Lab** | Bootcamp, university, interview | Clone's 147 LOC `SyntaxTreeProcessor` is *readable end-to-end*; ESLint's 20k LOC is not. Learner can breakpoint `Literal` vs `VariableDeclaration`, mutate `node.kind`, see `astring` regen in <1 s. No config fog. | P0 bugs mask lesson ("fixed" lie) | **APPROVE — after P0 fix + 30-test harness + snapshot**. Freeze after. Effort: 2 days. Highest ROI. |
| **U2** | **Portfolio / Interview Take-Home: "Build a tiny linter"** | Candidate, hiring manager | Demonstrates *trade-offs explicit* (ADRs), testing discipline (`RuleTester`), measurement (`bench`). The clone's 238 LOC + 7 ADRs + exhaustive QA is precisely what hiring managers score — not LOC. | Today fails trade-offs (B02 ships broken) | **APPROVE — after P0 fix + `docs/testing.md` case table**. Use as *project recovery* narrative. |
| **U3** | **Embedded Micro-Lint in REPL / Playground / Interview Runner (Browser/Worker)** | Platform Eng @ CodeRunner (hypothetical) | Bundle <50 KB, ESM, no `fs`, no native binary, <5 ms. ESLint needs `fs` + 5 MB + `globals` + config walk. Oxlint needs native binary impossible in browser. | Today: CLI tied to `fs`/`path`, no browser entry, no `export lint()`, `astring` lossy, top-level side effect | **CONDITIONAL — only if stakeholder names a consumer.** Effort: 1 sprint to extract `core/lint.js` export, browser `a.linted.js` via data-uri, WASM not needed. Gate: letter of intent from consumer. |
| **U4** | **Performance Demo — "Why hand-rolled `for..in` is wasteful"** | Internal tech talk | Clone's naive DFS `for..in` visits `loc` objects (2× nodes) vs `eslint-visitor-keys` table — measurable 50% waste, recursion stack overflow at 10k depth — great teaching contrast. | Needs bench `vitest bench` not yet written | **APPROVE as talk artifact** — 2-hour spike + benchmark. No productization. |
| **U5** | **Pre-commit Quick-Fix for 3-Silo Teams (enforce `const` + `quotes`)** | Tiny repo <10 files, no TS, teaching team | Clone's zero-config: `npx eslint-clone --file src/**/*.js` could be simpler than ESLint flat config for 1 rule — if `--fix` idempotent and comments preserved. | CI gate fails (exit 0), comments stripped, glob missing, quotes never fixed | **REJECT as product** — ESLint + `eslint --fix --rule 'quotes: [error,single]'` already gives this with correct fixes. No reason to fork. |
| **U6** | **Design System Playground — live "Var is bad" hint while typing** | Design-system docs site | Same embed argument as U3 but for `mdx`/`jsx` snippets inside docs — needs plugin | No support for `jsx`/TS, only JS | **REJECT** — needs parser abstraction first; `oxlint`/`biome` already handle JSX. |

**Decision:** **U1 + U2 + U4 are unconditionally approved** (educational). **U3 is the *only* product bet** and requires explicit stakeholder commitment before spend. **U5/U6 rejected** — existing tools dominate.

---

## 9. Differentiation — How Not to Lose to a Giant

> Warren-like question: *What can we do that ESLint/Biome/Oxlint cannot afford to do because it would hurt their core?*

### 9.1 Anti-Differentiation (What *Not* To Claim)

| Claim | Why It Fails Against Giant |
|-------|----------------------------|
| "Faster than ESLint in Node for your monorepo" | Rust (Oxlint 50×) already wins. JS cannot win throughput. |
| "More rules than ESLint" | Impossible with 238 LOC vs 13 years of rule tests. |
| "Drop-in replacement for `.eslintrc`" | Ecosystem expects flat config + 480 ported rules — clone has none. |
| "Formatter" | Biome owns lint+format single binary; `astring` is lossy vs Prettier/Biome formatter. |

### 9.2 Viable Differentiation Axes (If Path B Chosen)

| Axis | Claim | Why Giant Cannot Follow | Clone Implementation |
|------|-------|-------------------------|----------------------|
| **A1 — Size & Zero-Install** | `<50 KB gz ESM, no `fs`, no native binary, runs in browser/edge worker` | ESLint requires Node `fs` + config walk + plugin loader (5 MB); Oxlint requires Rust binary download (platform-specific); Biome bundle large | Extract `core/lint.js` (`espree` only) + `reporters/json.js`; replace `fs.writeFileSync` + `chalk` with `return {errors, fixed}`; publish `eslint-clone/browser` entry; replace `astring` with minimal `recast`-like or `escodegen` with single-quote option |
| **A2 — Teachability** | `npm i eslint-clone && open src/syntaxTreeProcessor.js` — readable in one sitting, ADRs explicit | Giants optimize for performance/coverage, not pedagogy; 20k LOC cannot be read in 30 min | Keep LOC <500, keep ADRs 001–007, add `docs/adr/ADR-008-browser-embed.md` decision |
| **A3 — Rule Minimalism as Feature** | Enforce *only* `no-var` + `quotes: single` + `semi: always` (3 rules) — *opinionated* not configurable | Giants are pluggable; they cannot ship a 3-rule opinionated preset without breaking extensibility promise | Hard-code 3 rules + option `{quotes:"single"}` only; sell as "opinionated micro-preset" not framework |
| **A4 — Instant Feedback** | `<5 ms snippet lint in typing debounced Worker` | Giants batch+cache for repo throughput; not optimized for per-keystroke debounce | `lunr`-like example: `worker.postMessage(code)` → `lint(code)` sync <5 ms (bench against `eslint4b` 50 ms) |

**Positioning statement for Path B (if validated):**

> **For browser REPLs that need instant JS hints, `microlint` (eslint-clone) is a <50 KB ESM linter that lints a snippet in <5 ms with zero install — unlike ESLint (5 MB, Node-only) and unlike Oxlint (native binary). It enforces only `no-var`→`const/let` + `quotes` + `semi`, not a replacement for your monorepo CI.**

If that sentence does not describe a named customer → **do not pursue A1–A4**.

---

## 10. Discovery Brief Canvas

| Canvas Block | Statement (evidence-linked) |
|--------------|------------------------------|
| **Problem** | We have a pedagogical linter shell that **demonstrates** Parse→Traverse→Report→Generate but **fails** its own fixture (0/10 fixes, 0% coverage, 4 crashes). Market already has ESLint (160M weekly, 120+ rules, transactional fixes, flat config) + Biome (8.8M, lint+format) + Oxlint (6.7M, 50× speed). Shipping a weaker reimplementation without fixing P0 correctness or naming a browser/embed niche will **erode trust** (false "fixed") and **learn wrong lessons** (lint is trivial). |
| **Goals (first horizon)** | **G1** correctness 10/10 fixes + 0%→80% branches; **G2** embeddability <50 KB browser ESM if a consumer named; **G3** idempotent loss-less `lint(lint(fixed).fixed) === fixed` + comments preserved; **G4** teaching artifact with workshop path |
| **Non-Goals** | 100+ rule parity, type-aware, JSX/TS parser plurality, daemon/cache/watch, Rust-beating Node throughput |
| **Competitors** | **ESLint 10** (incumbent, ecosystem, type-aware 47 unique diagnostics); **Biome 2.x** (1 tool lint+format, 330 rules, 8.8M); **Oxlint 1.x** (50× speed, 480 rules, 6.7M, no type-aware). Hybrid pattern `oxlint fast pass + eslint type-aware` is the 2026 best practice, not "replace everything" |
| **Differentiation** | Not speed, not rules. **Only wedge:** browser/edge snippet embed due to **size + no binary** (A1–A4). If wedge unvalidated, toy is honest positioning. |
| **Risks** | **P0:** 3 correctness bugs ship false-positive; **P1:** 12 crash/data-loss vectors; **Market:** 0 distribution vs 134M; **Perception:** "toy claimed as tool" backlash; **Sunk-cost:** polishing clone that Wilson QA already REJECTed as Not Done |

---

## 11. Risk Register & Strategic Bets

### 11.1 Product Risks (In x Out)

| Risk | Prob. | Impact | Mitigant | Cost if Ignored | Owner |
|------|-------|--------|----------|-----------------|-------|
| **Ship with P0 B02/B03 (false fixed)** | Certain (on fixture) | Critical — learner/hiring reviewer trust lost; demo lie | Fix B02 capitalization + B03 `astring` quote+comments in Phase 0; snapshot gate | Backlash, reject | Maria (gate) |
| **Path B without validated embed consumer** | High | High — 4–6 weeks waste, 0 adoption | Stakeholder must name *one* consumer + commit to `import {lint}` before Phase 1 | Burn sprint | PO |
| **Claiming Node perf vs Rust** | Certain to be challenged | Medium — credibility loss when benchmark proves 50× | Position on bundle/embed, not Node throughput | Public correction | Wilson |
| **Security/path traversal if service-ified** | Low today (local CLI), **Critical if browser service** | Arbitrary FS read if wrapped as API | Guard `path.resolve(cwd, file) must startWith cwd`, iterative traverse depth limit | CVE | Carla (STRIDE) |
| **Regression via no tests** | Certain | High — any rule edit breaks other (shared-ref bug D11) | `RuleTester` mini-harness + CI coverage gate before roadmap §14 | Whack-a-mole | Carla |

### 11.2 Technical Debt Summary (Wilson + Tiago)

| Debt | Size | Drag |
|------|------|------|
| God class `SyntaxTreeProcessor` 3 concerns + `Reporter` 2 concerns | 238 LOC but LCOM high | Cannot add 3rd rule without opening class (OCP violation) |
| `for..in` visitor + recursion risk | 10k depth → `RangeError` | DoS on malicious 10k-nested input |
| Hard `#private` + top-level side effects | 0% testable | Must fork `node --test` for every case |
| `astring` lossy (quotes double, comments stripped) | 4 comments + 7 quotes never fixed | Never idempotent |
| Missing `chalk` import + `alias` vs `short` + Windows colon sort | Error path itself crashes | DX betrayed |

All debt is **documented in 7 ADRs** (`docs/adr/ADR-001`–`007`) — trade-off is *simplicity wins* — but ADRs require stakeholder sign-off before extent.

---

## 12. Roadmap — From Educational Toy → Viable Niche Product (3 Horizons)

> **STOP principle:** No horizon 2 without horizon 0 exit criteria met + consumer named.

### Horizon 0 — Stabilize (P0, 1–2 days) — *Required for any public demo*

**Goal:** Make the clone tell the truth. `target/error.js` 10/10 fixes, no crash, truthful CI badge.

| Day | Fix | Doc Ref | Test That Proves It |
|-----|-----|---------|---------------------|
| **0.0** | `import chalk from "chalk"` in `src/index.js` (B01) | code-review B01 | E2E-01 `node src/index.js` → no `ReferenceError` |
| **0.1** | Hook `variableDeclaration` → `VariableDeclaration` (B02) | code-review B02 | TRAV-01 `VariableDeclaration` fires; VAR-01 `var a=1`→`const` |
| **0.2** | Single-quote fix: mutate `node.raw = `'${val.replace(/'/g,"\\'")}'`` + `astring` with preserved raw or switch to `recast` (B03) | ADR-002 | LIT-01 `fixed` contains `'hi'` not `"hi"` |
| **0.3** | `for..in` → `eslint-visitor-keys` iteration + `__proto__` guard (B07, B15) | ADR-005 | TRAV-02/SEC-03 |
| **0.4** | Sort: store `line/column` numeric, not `split(":")` (B04); `Map`→`Array` for errors (B05) | quality-report B04/B05 | REP-01 Windows NaN |
| **0.5** | `try/catch` `readFileSync`/`espree.parse`/`writeFileSync` → `chalk.red` + `process.exitCode 2` vs `1` for lint (B09) + `import.meta.url` guard + `#!/usr/bin/env node` shebang + `alias`→`short` + `path.parse` basename (B08,B12–B14) | architecture §10 gaps | E2E-04/05, UNIT-CLI-03 |
| **0.6** | `npm test` harness: `vitest` or `node:test` + `RuleTester` 30 tests + fixture snapshot `expected.linted.js` (comments preserved via `comment:true`) (B10) | docs/testing.md §7 | INT-06 10 errors; coverage |
| **0.7** | CI: `.github/workflows/ci.yml` 18/20/22/25 × ubuntu/windows + badge | testing.md §10 | CI green |

**Exit criteria H0:** `node src/index.js --file target/error.js` reports **10 errors (7 quotes + 3 var)**; `error.linted.js` contains `const/let`+`'`+`// text` preserved; all error paths friendly; coverage ≥80% branches local; stakeholder approves `docs/discovery.md`.

**Effort vs Value:** 1–2 days → unlocks U1/U2/U4 instantly, and is *prerequisite* for any Path B.

### Horizon 1 — Test & Quality Gate (3–5 days) — *Turn toy into reliable artifact*

- Land `docs/testing.md` full harness (40 unit + 10 int + 8 E2E = 58 tests) + `fast-check` property (idempotent + no-SyntaxError 200 runs) + `stryker` mutation 70%.
- Split `SyntaxTreeProcessor` seams: extract `traverser.js`, expose `getVariablesForTest()` / `getErrorsForTest()` or `Symbol.for("test:private")` without breaking encapsulation.
- `Map<name>` → per-scope `Map` (or at minimum warn on shadowing) — ADR-004 amend.
- Implement `--help`, `--version`, `--fix` vs report-only split (`--fix` applies edits, default report-only), `process.exitCode = errors.length?1:0`.

**Exit criteria H1:** CI badge **passing** on `main`; coverage **80%+ branches**; `stryker` **70%** killed; `npm test` replaces placeholder.

### Horizon 2 — Decouple Architecture (1–2 weeks) — *Make adding a 3rd rule trivial*

**Goal:** OCP — new rule = add file, not edit God class.

```
CLI (yargs, glob) → Parser Port (espree adapter)
 → Traverser (visitorKeys, iterative stack)
 → RuleEngine (Rule[] → Diagnostics[] with fix ranges)
 → Fixer (SourceCodeFixer: diagnostics[].fix → sorted edits → fixedSource)
 → Formatter (stylish/json) → Writer (atomic tmp→rename)
ScopeManager (per-scope Map) sits beside RuleEngine
```

- Define **`Rule` contract**: `interface Rule { meta:{name, fixable?: "code"|"whitespace", type: "problem"|"suggestion"}, create(context:RuleContext): Visitor }`.
- Extract `rules/singleQuote.js`, `rules/preferConst.js` (+ `rules/semi.js` as 3rd proof that interface works).
- Replace whole-file `astring` regen with **range edits** (`fixer.replaceText(node.range, "'hi'")`) + `SourceCodeFixer`.
- Preserve comments via `espree` `comment:true, tokens:true, range:true` → `recast`-like print or `escodegen` with `comment:true`.

**Exit criteria H2:** Adding `semi` rule requires only `src/rules/semi.js` + `rules/index.js` entry; no edit to `traverser`. Test: `semi` valid/invalid + fix `var a=1`→`var a=1;` snapshot.

### Horizon 3 — Embed & Position as Niche (2–4 weeks) — *Only if U3 validated*

- **Browser entry:** `src/browser.js` → `export function lint(code:string, opts:{quotes:'single'}):{errors, fixed}` with zero `fs`/`chalk`/`path`; web worker example `example/worker.html`.
- **Bundle:** `vite build` → `dist/browser.js` <50 KB gz; benchmark vs `eslint4b` 50 ms → <5 ms for 1 kLOC snippet.
- **Flat-like minimal config:** `eslint-clone.config.js` = `export default defineConfig({rules:{"quotes":"single","no-var":"error"}})` via `defineConfig` helper that validates `Rule` severity.
- **Formatter ports:** `--format json|stylish` (machine-readable for embedding).
- **Docs:** Migration guide `Use ESLint/Oxlint if … else use microlint if …` + decision tree.

**Non-functional targets (H3):**

| NFR | Target | Measures |
|-----|--------|----------|
| Lint latency p95 | <100 ms per file (<1k LOC Node); <5 ms snippet browser | `vitest bench` |
| Fix idempotency | `lint(lint(code).fixed).fixed === lint(code).fixed` | property test 200 |
| Coverage | ≥80% branches (maintained) | `c8`/`v8` |
| No crash | 100% graceful exit 2 on malformed JS, not stack | fuzz `espree.parse` failures |
| DX | `npx eslint-clone --help` | manual |

**Freeze criteria:** If after H0–H2 no named embed consumer passes *U3 validation interview* ("would you `npm i eslint-clone/browser` today?"), **freeze product roadmap** and publish as **educational repo archived** — the 238→~500 LOC journey + docs remain portfolio-grade.

---

## 13. Validation Plan — What We Must Prove Before Investing

### 13.1 Stakeholder Interviews (5 scripted questions — answer before H1 spend)

1. **Who will be harmed if we archive the clone today?** → Name or "no one" (then Path A is honest).
2. **Carlos test:** Would a platform REPL pay ~2 days/year to keep a 3-rule browser linter vs. shim `eslint`? → Letter of intent or no.
3. **Rule value:** Rank `no-var`, `quotes`, `semi`, `no-unused-vars`, `eqeqeq` — would `no-var+quotes` alone make your editor materially better? If `no-unused-vars` is top → clone cannot win.
4. **When is 5 ms vs 50 ms decisive?** → Per keystroke debounce vs per-save CI? Only first justifies microlint.
5. **Open-source posture:** Are we comfortable publishing a comparison table that says *"Use ESLint/Oxlint instead for monorepos"* — i.e., honesty over adoption? If not, clone will be seen as dishonest fork.

### 13.2 Technical Validation Experiments (Cheap → Expensive)

| Experiment | Cost | Artifact | Pass Gate |
|------------|------|----------|-----------|
| **E1 — Fix P0 and snapshot** | 2 days | `error.linted.js` snapshot, coverage report | 10/10 fixes, 80% branches local |
| **E2 — Browser bundle spike** | 0.5 day | `npx vite build src/browser.js --outDir dist` → `dist/*.js` size | `<50 KB gz` |
| **E3 — Latency bench** | 0.5 day | `vitest bench` compare `lint('var a=1')` vs `eslint4b` vs `oxlint --format json` on 1 kLOC | `<5 ms` vs `~50 ms` |
| **E4 — Consumer interview (Carlos)** | 1 day scheduling | Notes + decision go/no-go on Horizon 3 | Commit or freeze |
| **E5 — ADR review** | 1 hour | Signed ADRs 001–007 + new 008 (browser) | Wilson sign-off |

**No Horizon 3 ticket moves to sprint planning until E2–E4 pass.**

---

## 14. Decision Matrix — Build / Borrow / Abandon

| Option | What It Means | When To Pick | Investment | Outcome |
|--------|---------------|--------------|------------|---------|
| **A — Borrow (recommended for prod lint)** | Do not extend clone. For monorepo CI: `eslint + @typescript-eslint` for type-aware, `oxlint` fast pass in front, `biome` if you want lint+format fusion. | You lint a repo, need >5 rules, need TS. **This is 95% of teams in 2026.** | `npm i -D eslint; npx @eslint/migrate-config` migration ~1 day; hybrid `oxlint + eslint` halves CI | Best quality-per-dollar; do not reinvent. |
| **B — Build Tiny (niche `microlint`)** | H0→H1→H2→H3 as above. Clone becomes `microlint` npm alias, not `eslint` competitor — 3 rules, browser embed, <50 KB. | You can *name* a browser REPL/platform consumer who will `import {lint}` tomorrow. | H0 2 days + H1 5 days + H2 2 weeks + H3 4 weeks (~6 weeks) | Viable only with named consumer; if no consumer, it reverts to Toy |
| **C — Educational Toy (recommended for this repo)** | **Fix P0 (2 days), ship harness (5 days), archive as `eslint-clone — learn AST`**. README honestly says "NOT FOR PRODUCTION — use ESLint/Biome/Oxlint instead; see comparison table". Tag `v1.1.0-teaching`. | No named embed consumer — which is the current evidence state. | **2–7 days** | Portfolio + teaching artifact with integrity; no false claims; highest ROI per week |
| **D — Abandon** | Delete repo, recommend ESLint docs | Not recommended — sunk 238 LOC + ADRs + QA analyses have educational value even frozen. | 0 | Waste of learning artifact |

**Maria recommendation today (2026-08-29):** **Pick C, but keep B as conditional.** Concrete next step:

> **This week:** Fix H0 P0 (B01–B03) + land `docs/testing.md` harness + snapshot. Update `README` with honest comparison table (this discovery + arch). Tag `v1.1.0-teaching`. Then **pause**. Schedule 2 consumer interviews (Carlos persona) within 2 weeks. If either says "yes we would import microlint next sprint", **unpause H2→H3**. Otherwise **archive** with pride — a correct teaching repo outranks a broken product claim.

---

## 15. Appendices

### A. Data Sources & Methodology

| Source | What It Provided | Accessed | URL |
|--------|------------------|----------|-----|
| `eslint.org/docs/latest/use/configure/configuration-files` | Flat config `eslint.config.js` array shape, `files/ignores/extends/language/plugins/rules/settings` | 2026-08-29 via `websearch` | https://eslint.org/docs/latest/use/configure/configuration-files |
| `eslint.org/docs/latest/contribute/architecture` | `lib/api.js`, `Linter.verify`, `estraverse` enter/exit, `eslint-scope` | 2026-08-29 | https://eslint.org/docs/latest/contribute/architecture |
| `eslint.org/docs/latest/extend/custom-rules` | `meta.fixable`, `context.report({fix})`, suggestions | 2026-08-29 | https://eslint.org/docs/latest/extend/custom-rules |
| `eslint.org/blog/2026/01/eslint-2025-year-review` | **70.713M weekly Dec 2025 (+65% YoY), 2.96B total 2025, v9 36M vs v8 26M** | 2026-08-29 via exa/websearch | https://eslint.org/blog/2026/01/eslint-2025-year-review/ |
| `npmjs.com/package/eslint` | **v10.9.1, 160.4M weekly Aug 24 2026, 24,670 dependents**, 2013 creation | 2026-08-29 | https://www.npmjs.com/package/eslint |
| `pkgpulse.com/guides/biome-vs-eslint-vs-oxlint-2026` | **May 14 2026 snapshot: ESLint 134M, ts-eslint 106M, Biome 8.8M, Oxlint 6.7M** + matrix | 2026-08-29 | https://www.pkgpulse.com/guides/biome-vs-eslint-vs-oxlint-2026 |
| `devtoolbox.blog — ESLint vs Biome vs OxLint: Which Is Fastest in 2026?` | **14.2 s ESLint / 0.9 s Biome / 0.31 s Oxlint on 180k LOC (50×)**, hybrid 14.2→4.8 s, 287/198/174 issues, 47 ESLint-only type-aware | 2026-08-29 | https://devtoolbox.blog/eslint-vs-biome-vs-oxlint-fastest-javascript-linter-2026/ |
| `eslint.org/docs/latest/rules/` | Rule categories (Possible Problems / Suggestions / Layout Frozen), ✅ 🔧 💡 ❄️ taxonomy | 2026-08-29 via Exa fetch | https://eslint.org/docs/latest/rules/ |
| `eslint.org/docs/latest/use/migrate-to-9.0.0` | Flat-config breaking changes, Node ≥18.18, `eslint:recommended` updated, `@eslint/v8-to-v9-config` codemod | 2026-08-29 | https://eslint.org/docs/latest/use/migrate-to-9.0.0 |
| Local repo ground truth | `src/*` 238 LOC, 16 commits, `target/error.js` fixture (435 B, 22 LOC) vs `error.linted.js` (337 B, 12 LOC), 7/10 error collapse, `README` 2 lines | 2026-08-29 `read`+`grep` | `docs/architecture.md`, `docs/analysis/code-review.md`, `docs/analysis/quality-report.md` |

**Research method:** 1) Cold `websearch` (query → highlights), 2) `Exa_web_fetch` on 2 best URLs for full markdown, 3) cross-check npm registry live vs blog vs pkgpulse (triangulated; variance is window definition), 4) local repo `read` for internal measurements. No hallucinated version numbers — when conflict, blog's fixed window (Jan 1–Dec 31 2025) preferred; npm live values reported with timestamp.

### B. Competitive Snapshot — One-Slide Summary

```
ESLint 10  ■■■■■■■■■■■■■■■■■■■■ 134M weekly 120+ rules ████████ Type-aware 47 unique
Biome 2    ■ 8.8M  330 rules  lint+format single binary  0.9s (15×)
Oxlint 1   ■ 6.7M  480 rules  Rust 0.31s (50×)            Hybrid 4.8s real best practice
Clone 0    · 0     2 rules    report-only+dead var  0% coverage  238 LOC teaching artifact
→ 50× speed already owned by Rust. 240× rules already owned by incumbent.
  Clone's only unclaimed cell: <50KB browser ESM lint for snippets.
```

### C. Glossary

| Term | Meaning |
|------|---------|
| **Flat config** | `eslint.config.js` array-of-objects config (v9 default, eslintrc deprecated, needs codemod) |
| **Fixable** | `meta.fixable = "code"|"whitespace"` + `context.report({fix})`; `SourceCodeFixer` transactional |
| **RuleTester** | ESLint test harness `valid:[{code}]` `invalid:[{code,errors,output}]` — clones miss it and thus miss P0 bug |
| **Scope manager** | `eslint-scope.analyze(ast, visitorKeys)` → tracks shadowing, hoisting, block scope |
| **Visitor keys** | `eslint-visitor-keys` table: child keys per node type → O(n) not `for..in` |
| **Oxc** | Rust toolchain project (Rolldown, Oxlint) — Oxlint is its linter, 50× claim source |
| **Type-aware** | Rules needing TypeScript type checker (`no-floating-promises`) — even Oxlint doesn't do these in 2026 |
| **Idempotent** | `lint(fixed).fixed === fixed` — required so editors don't flip-flop |
| **Lossy regen** | `astring.generate(ast)` with default (double quotes, 2-space indent, no comments) destroys original style |

### D. Open Questions for Stakeholder Review (Block Merge Until Answered)

1. **Do we have a named Carlos?** Name the consumer or admit educational scope.
2. **Is `<50 KB browser` worth 240× fewer rules to that consumer?** Or would they accept `eslint4b` shim?
3. **Do we endorse honest README positioning ("Use ESLint for prod")?** If not, we risk credibility.
4. **Will PO accept `exit 0 always` as CI blocker?** (H0 gate fixes it).
5. **Scope of allowed parsers?** JS-only documented limit vs TS ambition (ADR-001).
6. **Budget for H1 coverage?** 80% branches is a week, not a day — approve or cut scope to H0-only.
7. **Archival posture:** If no consumer in 2 weeks, may we `archive` with `v1.1.0-teaching` tag rather than keep polishing?

### E. Change Log

| Ver | Date | Author | Change |
|-----|------|--------|--------|
| 1.0 | 2026-08-29 | Maria (analyst) | Initial discovery brief: 5-whys, goals/non-goals, adoption/performance ground truth live, gap matrix, U1–U6 use cases, differentiation A1–A4, Horizon 0–3 roadmap gated on consumer, decision matrix C-with-B-conditional |

---

*Generated by Maria 🔍 — perguntas antes de suposições, contexto é rei, stakeholders são chave, requisitos claros. Dados de `eslint.org` (2025-2026), `npmjs.com` live 2026-08-24, `pkgpulse/devtoolbox` benchmarks. **STOP — aguardar direção do stakeholder antes de implementar roadmap Horizon 1+.** Próximo comando: `CR` (check-readiness) ou `create-prd`.*

