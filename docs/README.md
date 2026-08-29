# 📚 Documentation — eslint-clone

> **Vanilla JS linter in 238 LOC — Parse → Traverse → Report → Generate.**  
> *Party-mode deep dive: architecture + code + QA + DevOps + UX + discovery consolidated in one beautiful, structured hub.*

---

## 🗺️ Navigation

| Section | File | What you'll find | Author & Status |
|---------|------|------------------|-----------------|
| **🌟 Start Here** | [`getting-started.md`](./getting-started.md) | 30-second demo, install, CLI reference, first lint | Sofia + Paige — NEW |
| **📖 Discovery & Strategy** | [`discovery.md`](./discovery.md) | 5 Whys, personas, competitive analysis (ESLint/Biome/Oxlint 2025-26), gap matrix | Maria · 2026-08-29 |
| **🏗️ Architecture** | [`architecture.md`](./architecture.md) | C4 model, data-flow, component deep dive, SOLID, STRIDE, 7 ADRs | Wilson · 687 lines |
| **🧩 ADRs** | [`adr/`](./adr/) | 7 Architecture Decision Records + index | Wilson · 7 files |
| **📏 Rules** | [`rules.md`](./rules.md) | `single-quote` + `prefer-const/let` spec, examples, edge cases | Tiago + Carla — NEW |
| **⚙️ Configuration** | [`configuration.md`](./configuration.md) | No-config today, flat-config proposal, plugin contract | Wilson — NEW |
| **🔌 API** | [`api.md`](./api.md) | CLI + programmatic `lint(code)` (current vs proposed) | Tiago — NEW |
| **🛠️ Development** | [`development.md`](./development.md) | Local setup, project layout, conventions, branching | Tiago + Atlas — NEW |
| **🚀 Deployment** | [`deployment.md`](./deployment.md) | CI/CD, Docker, release, security hardening | Atlas — NEW |
| **🎨 UX & CLI Design** | [`ux.md`](./ux.md) | DX audit, heuristics, accessibility, improvements | Sofia — NEW |
| **🧪 Testing** | [`testing.md`](./testing.md) | Strategy pyramid, 48 branches gap, 58 test plan, snippets | Carla · 948 lines |
| **🔍 Code Review** | [`analysis/code-review.md`](./analysis/code-review.md) | Line-by-line 15-bug catalog + fixes | Tiago · 71 KB |
| **🛡️ Quality Report** | [`analysis/quality-report.md`](./analysis/quality-report.md) | 8-dimension adversarial + STRIDE + DoD gate | Carla · 56 KB |
| **🗺️ Roadmap** | [`roadmap.md`](./roadmap.md) | H0→H3 gated roadmap, exit criteria | Maria + Wilson — NEW |
| **📦 Root README** | [`../README.md`](../README.md) | Hero, demo, competitive summary, docs map | Synthesized party-mode |

---

## 🎯 Reading Paths

**⏱️ 5 min — Executive:** `README.md` (root) → `discovery.md` §1 + §6 → `architecture.md` §1 → `quality-report.md` §1

**👓 30 min — Workshop Student:** `getting-started.md` → `rules.md` → `architecture.md` §3–§4 (diagrams) → `target/error.js` before/after

**🔧 2 h — Contributor:** `development.md` → `analysis/code-review.md` → `testing.md` §6 (test plan) → `architecture.md` §11 (bugs) → pick a P0

**🧐 Deep Audit:** `architecture.md` → `analysis/code-review.md` → `analysis/quality-report.md` → `adr/` → `testing.md`

---

## 📊 Project At-a-Glance

```
238 LOC  ·  3 deps (espree, astring, chalk)  ·  Node ≥18  ·  ESM
52  index.js (CLI)  ·  147 syntaxTreeProcessor.js (God class)  ·  39 reporter.js
0 tests (placeholder)  ·  3 P0 bugs  ·  12 P1  ·  7 ADRs  ·  16 commits
```

```mermaid
flowchart LR
    A[Dev: --file target/error.js] --> B[src/index.js<br/>parseArgs + fs + espree]
    B --> C[SyntaxTreeProcessor<br/>traverse + 2 rules<br/>mutate AST]
    C --> D[Reporter<br/>sort + chalk + astring<br/>write .linted.js]
    D --> E[Console + error.linted.js]
    style B fill:#438dd5,color:#fff
    style C fill:#85bbf0,color:#000
    style D fill:#85bbf0,color:#000
```

**Health:** 🔴 Not Done (DoD 0/8) — see `quality-report.md` §8 · **Next:** Fix P0 1–2 d → `v1.1.0-teaching`

---

## 🧭 How This Hub Was Built

> **Party-mode:** 6 specialists in parallel (Wilson · Tiago · Carla · Atlas · Sofia/Paige · Maria) + sequential-thinking planning + online research (eslint.org, npm live, benchmarks). Every doc cross-links to every other — no silo.

- **Wilson** — C4, data-flow, debt register, ADRs
- **Tiago** — 147-line line-by-line, 15 bugs with fix snippets
- **Carla** — 48 branches, 31 BVA points, 58 master test cases, STRIDE
- **Atlas** — CI (3-matrix), Dockerfile, provenance, `engine-strict`
- **Sofia/Paige** — CLI UX heuristics + docs IA
- **Maria** — 5 Whys, 160M weekly evidence, 1.2% coverage math, gated roadmap

---

## 🔗 External References (live Aug 2026)

- [ESLint 2025 Year in Review — 70.7M weekly, 2.96B total](https://eslint.org/blog/2026/01/eslint-2025-year-review/)
- [ESLint Architecture — Linter.verify & languages](https://eslint.org/docs/latest/contribute/architecture/)
- [Biome vs ESLint vs Oxlint — 134M / 8.8M / 6.7M](https://www.pkgpulse.com/guides/biome-vs-eslint-vs-oxlint-2026)
- [DevToolbox — 14.2s / 0.9s / 0.31s (50×)](https://devtoolbox.blog/eslint-vs-biome-vs-oxlint-fastest-javascript-linter-2026/)
- [npm eslint — 160M weekly, 24.6k dependents](https://www.npmjs.com/package/eslint)

---

*Last rebuilt: 2026-08-29 · Supervisor: Avanade Method · Economy: OFF for beauty*
