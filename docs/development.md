# 🛠️ Development — eslint-clone

> **Contributor field guide.** 238 LOC, but with 15 hiding bugs. Follow this and you'll land the H0 fixes without regressing the workshop path.

---

## 1. Local Setup

```bash
node -v      # ≥18.18 (22 LTS recommended, matches CI matrix)
npm -v       # ≥10
nvm use      # respects .nvmrc → 22.17.0

npm ci       # deterministic (lockfile v3)
npm run lint # currently: eslint-clone --file target/error.js (needs npm link)
npm start    # node src/index.js --file target/error.js
```

**Repo layout:**

```
eslint-clone/
├── src/
│   ├── index.js                 # 52 LOC CLI orchestrator — side-effect script today
│   ├── syntaxTreeProcessor.js   # 147 LOC God class — traverse + 2 rules + mutate
│   └── reporter.js              # 39 LOC sort + chalk + astring + write
├── target/
│   └── error.js                 # 22 LOC fixture — the teaching specimen
├── docs/
│   ├── README.md                # docs hub (this file's parent)
│   ├── getting-started.md       # 30-sec demo + CLI ref
│   ├── architecture.md          # Wilson C4 + debt register (687 LOC)
│   ├── discovery.md             # Maria 5 Whys + market (666 LOC)
│   ├── rules.md                 # R01/R02 spec
│   ├── configuration.md         # no-config today, flat proposal H2
│   ├── api.md                   # CLI vs future lint(code)
│   ├── development.md           # ← you are here
│   ├── deployment.md            # Docker + CI + release
│   ├── testing.md               # Carla pyramid + 58 cases (948 lines)
│   ├── ux.md                    # CLI heuristics
│   ├── roadmap.md               # H0→H3 gates
│   ├── adr/ADR-001..007.md      # parser/astring/chalk/Map/traversal/no-config/ESM
│   └── analysis/code-review.md  # Tiago 15 bugs line-by-line
│       └──/quality-report.md    # Carla 8-dim adversarial
├── .github/workflows/ci.yml     # 3-matrix Node (18/20/22) + audit + artifact
├── .nvmrc / .node-version       # 22.17.0
├── .npmrc                       # engine-strict=true, provenance=true
├── Dockerfile                   # multi-stage 22-alpine non-root appuser + tini
├── .gitignore                   # Node generic
├── error.linted.js              # output (gitignored? currently committed — should ignore)
├── LICENSE                      # MIT 2024 Samuel Ricardo
└── package.json                 # {type:module, bin:eslint-clone→src/index.js}
```

**Deps depth:**

```
eslint-clone@1.0.0
 ├─ astring@1.8.6
 ├─ chalk@5.3.0
 └─ espree@10.0.1
    ├─ acorn@8.11.3
    ├─ acorn-jsx@5.3.2
    └─ eslint-visitor-keys@3.4.3
```

---

## 2. Scripts Contract

| Script | Today | H1 (proposed) |
|--------|-------|---------------|
| `npm test` | `echo "Error: no test specified" && exit 1` (placeholder) | `vitest run --coverage` |
| `npm run test:watch` | — | `vitest` |
| `npm run test:node` | — | `node --test --test-coverage test/**/*.test.js` |
| `npm run bench` | — | `vitest bench` |
| `npm run lint` | `eslint-clone --file target/error.js` (broken without `npm link`) | `eslint .` (self-lint) |
| `npm start` | `node src/index.js --file target/error.js` | same |

Add above to `package.json` per Atlas §3 remediation.

---

## 3. Code Style & Conventions

**Language:** Vanilla JS, ESM only (`type:module`), Node ≥18 parseArgs. No transpilation, no TS (keep <500 LOC).  
**Formatting:** 2-space indent via `astring`; propose `prettier` or `biome` for self-lint in H1.  
**Commits:** Conventional-ish with emojis per `git log` (`:sparkles:` feat, `:gear:` config, `:tada:` release). Proposal: migrate to `commitlint` (`feat:`, `fix:`, `docs:`) gated in `.husky/commit-msg`.  
**Branching:** `main` direct today (16 commits). Proposal: `feature/*` + PR + Wilson/Carla approval per `quality-report.md` §8.

**Standards to enforce soon:**

```json
{
  "engines": { "node": ">=18.18.0" },
  "engineStrict": true,
  "files": ["src/", "README.md", "LICENSE"],
  "main": "src/index.js"
}
```

**Naming:**

- `nodeDeclaration` param should be `node` (it receives `Literal`, `ExpressionStatement`, etc.)
- `varName` → `baseIdentifier` (`a` in `a.b.c`)
- Keep `column+1` comment — 0-based → 1-based human col

---

## 4. The 15-Bug Fix Sequence (Do In Order)

*Order maximizes test ROI — seams first, then bugs, then coverage.*

| Step | Bug | File | One-liner fix |
|------|-----|------|---------------|
| 0 | Add seam | `src/index.js` | `import chalk from "chalk"` top; wrap in `export function main(opts){}` + `if(import.meta.url===file://${process.argv[1]}) main()` guard; add `#!/usr/bin/env node` shebang |
| 1 | **B01** | `index.js:24` | `import chalk` (crushes ReferenceError) |
| 2 | **B12** | `index.js:14` | `alias:"f"` → `short:"f"` |
| 3 | **B14** | `index.js:1` | `#!/usr/bin/env node` + `chmod +x` |
| 4 | **B08** | `index.js:29` | `path.basename(..., ".js")` → `path.parse(filePath).name` |
| 5 | **B02** | `syntaxTreeProcessor.js:113` | `variableDeclaration` → `VariableDeclaration` |
| 6 | **B07** | `syntaxTreeProcessor.js:119` | `for..in` → `for (const key of (visitorKeys[node.type] ?? Object.keys(node)))` |
| 7 | **B03** | `syntaxTreeProcessor.js:29` + `reporter.js:21` | Mutate `node.raw = "'"+value.replace(/'/g,"\\'")+"'"` + `astring` `comments:true` or switch `recast` |
| 8 | **B10** | `reporter.js:21` | `espree.parse(...,{comment:true})` + preserve via `astring` `comments` or `recast` |
| 9 | **B04** | `reporter.js:10` | Store `line/col` numeric in `#storeError`, `slice(-2)` or numeric `Number()` sort |
| 10 | **B09** | `index.js:38` + `reporter.js:21` | `try/catch` read/parse/write → `process.exitCode=1/2` |
| 11 | **D04** | `reporter.js:30` | `if(errors.length) process.exitCode=1` |
| 12 | **B11** | `syntaxTreeProcessor.js:35` | Per-declarator `node` clone, not shared ref |
| 13 | **B15** | `syntaxTreeProcessor.js:54` | Robust `varName = extractBaseIdentifier(left)` handling `a.b.c`, `a[0]` |

**After each:** run `node src/index.js --file target/error.js` + `git diff error.linted.js` against `test/snapshots/error.linted.expected.js`.

---

## 5. Adding a Feature (Example: `semi` rule)

1. Ensure **H0 done** (10 errors, 0 crashes, `process.exitCode` correct)
2. Add `test/unit/semi.test.js` from `testing.md` §7 harness first (TDD)
3. Implement `src/rules/semi.js` **without** editing `SyntaxTreeProcessor` — prove `Rule` seam via `H2` split
4. Register in `src/rules/index.js`
5. Run `npm test -- semi` + `stryker` mutant `semi`→`comma`
6. PR with Wilson ADR amendment + Carla QA repro as evidence

See `configuration.md` §4 (`Rule` interface) + `roadmap.md` H2.

---

## 6. Editor Integration

- **VS Code:** `eslint` extension won't read `eslint-clone`; for demo use `Tasks → Run lint`.
- **Browser embed (H3):** `vite build src/browser.js --outDir dist` (<50 KB gz target) — see `deployment.md` §5.

---

*See also: `analysis/code-review.md` (Tiago §6 SOLID + §8 per-method deep dive), `testing.md` §7 (RuleTester harness), `ux.md` (CLI DX debt).*
