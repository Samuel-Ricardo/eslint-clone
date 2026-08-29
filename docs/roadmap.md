# 🗺️ Roadmap — eslint-clone (Gated)

> **Owner:** Maria (demand) + Wilson (architecture) + Carla (DoD) · **Date:** 2026-08-29 · **Status:** DRAFT — No horizon 2 without horizon 0 exit + consumer named  
> **Principle:** *Fix the lie before adding a rule. Prove the wedge before building embed.*

---

## 0. Gate Principle — STOP

```
H0 (Stabilize 1–2 d) → CI can gate  ──►  H1 (Test 3–5 d) → 80% branches  ──►  H2 (Decouple 1–2 w) → Rule seam  ──►  H3 (Embed 2–4 w) → browser <50KB
      │ exit: 10/10 fixes, 0 crashes               │ exit: 58 tests, mutation 70%               │ exit: 3-rule OCP proof                 │ exit: named REPL imports tomorrow
```

---

## 1. Horizon 0 — Stabilize (P0, 1–2 days) — **MUST DO**

**Goal:** Make clone tell the truth. Demo `target/error.js → error.linted.js` reports 10 errors (7 quotes + 3 var) and actually fixes them, 0 crashes.

### Checklist

| Step | Bug | File | Fix |
|------|-----|------|-----|
| 1 | **B01** | `index.js:24` | `import chalk from "chalk"` |
| 2 | **B12** | `index.js:14` | `alias:"f"` → `short:"f"` |
| 3 | **B14** | `index.js:1` | `#!/usr/bin/env node` + `chmod +x` |
| 4 | **B08** | `index.js:29` | `path.parse` not `basename(..., ".js")` |
| 5 | **B02** | `syntaxTreeProcessor.js:113` | `variableDeclaration` → `VariableDeclaration` |
| 6 | **B07** | `syntaxTreeProcessor.js:119` | `for..in` → `visitorKeys` allow-list |
| 7 | **B03** | `processor:29` + `reporter:21` | Mutate `node.raw` or switch `recast` |
| 8 | **B10** | `reporter:21` | `espree` `comment:true` preserves `//` |
| 9 | **B04** | `reporter.js:10` | Numeric sort + Windows `C:\:` not NaN |
| 10 | **B09** | `index.js:38` | `try/catch` read/parse/write |
| 11 | **D04** | `reporter.js:30` | `process.exitCode = errors.length ? 1 : 0` |

### Exit Criteria H0

```bash
node src/index.js --file target/error.js
# → 10 errors (7 single-quote + 3 var→const/let) sorted
# → error.linted.js contains const/let + ' + // preserved
# → exit code 1
```

**Release tag after H0:** `v1.1.0-teaching` — the frozen, honest **Toy**. If no consumer for H3, **stop here.**

---

## 2. Horizon 1 — Test & Quality Gate (3–5 days)

**Goal:** CI badge **passing**, coverage **80%+ branches**.

- [ ] Land `docs/testing.md` harness (58 tests: 40 unit + 10 integration + 8 E2E)
- [ ] Snapshot `test/snapshots/error.linted.expected.js` (10/10 fixes)
- [ ] Property tests (fast-check 200 runs): idempotent, no SyntaxError
- [ ] Mutation `stryker` ≥70% killed
- [ ] CI flip: `continue-on-error:true` → `false`; branch protection requires `ci-success`

### Exit Criteria H1

```bash
npm test && npm run coverage:check  # 80% branches
npm run test:mutation               # ≥70% killed
git push                            # GH matrix 18/20/22 green
```

---

## 3. Horizon 2 — Decouple Architecture (1–2 weeks)

**Goal:** OCP — adding a rule = adding a file, not editing God class.

```
CLI → Linter.verify(ast, rules) → Rules (Rule[]) → Fixer (edits[]) → Formatter → Writer
```

- [ ] Rule interface `interface Rule { meta, create(ctx):Visitor }`
- [ ] Split `SyntaxTreeProcessor` into `traverser.js` + `singleQuote.js` + `preferConst.js` + `scopeManager.js`
- [ ] Fixer `src/fixer.js` transactional, sorted, overlap rejected, `verifyAndFix()` ≤10 passes
- [ ] Third rule `semi:always` as OCP proof
- [ ] CLI refactor: pure `lint(code, opts)` (see `api.md` §2)
- [ ] Config loader `eslint-clone.config.js` (see `configuration.md`)
- [ ] Formatter port `stylish` + `json`

### Exit

Adding `rules/noConsole.js` is **<50 LOC, 1 file + 1 registry line**, all tests green, `lint(lint(code).fixed)` idempotent.

---

## 4. Horizon 3 — Embed as `microlint` (2–4 weeks) — **ONLY IF VALIDATED**

> **Gate:** Stakeholder must name consumer who says _"we'd `import {lint}` tomorrow"_ (see `discovery.md` §13).

**Goal:** Browser micro-lint — the only wedge vs ESLint/Biome/Oxlint.

| Axis | Build |
|------|-------|
| **A1** | `src/browser.js` `<50 KB gz` ESM, no `fs`, Worker |
| **A2** | Keep LOC <500, ADRs |
| **A3** | Only `no-var`+`quotes`+`semi` (3 rules) opinionated |
| **A4** | `<5 ms snippet lint` vs `eslint4b` 50 ms |

- [ ] `vite build src/browser.js --outDir dist` → `dist/browser.js`
- [ ] `examples/worker.html` debounced demo
- [ ] Benchmark + publish `exports: {".": "./src/core/lint.js", "./browser": "./dist/browser.js"}`

### Exit

Named consumer imports `microlint` in REPL; honest README decision tree.

---

## 5. NFR Targets

| NFR | Target | Measurement |
|-----|--------|-------------|
| Lint latency p95 | <100 ms Node · <5 ms browser | `vitest bench` |
| Fix idempotency | converges ≤2 passes | `fast-check` |
| Coverage | ≥80% branches, 70% mutation | `v8`/`c8` + `stryker` |
| No crash | 100% graceful exits | fuzz |
| DX | `npx eslint-clone --help` works | E2E |
| Bundle (browser) | <50 KB gz | `vite build --report` |

---

## 6. Decision Matrix

| Option | When | Effort |
|--------|------|--------|
| **A — Toy `v1.1.0-teaching`** | No embed consumer | 1–2 d |
| **B — Microlint niche** | One named browser consumer | ~6 w |
| **C — Borrow (giants)** | Repo / TS / need `import` | 0 |
| **D — Abandon** | No consumer, no teaching need | 0 |

**Recommendation:** **Ship H0 → `v1.1.0-teaching`, pause.** Book 2 consumer interviews. If either says _"we'd import tomorrow"_ → unpause H2→H3; else **archive**.

*See: `discovery.md` §10 Canvas, `architecture.md` §14, `deployment.md` §6, `testing.md` §10.*
