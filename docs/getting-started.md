# 🚀 Getting Started — eslint-clone

> **30 seconds from clone to first lint.** No config. No plugins. One file in, one file out.

---

## 1. Prerequisites

| Requirement | Version | Check |
|-------------|---------|-------|
| **Node.js** | `≥18.18` (≥20.9 or ≥21.1 for espree@10). Recommended **22 LTS** (see `.nvmrc`) | `node -v` → `v22.17.0` |
| **npm** | `≥10` | `npm -v` |
| **OS** | Linux / macOS / Windows (WSL OK) | — |

> ⚠️ Project was authored on **Node 25.4 (odd/current)** — works, but CI matrices on `18/20/22` per Atlas. Use `nvm use` or `volta`.

---

## 2. Install

```bash
git clone https://github.com/Samuel-Ricardo/eslint-clone.git
cd eslint-clone
npm ci              # deterministic — uses package-lock.json v3
```

**Verify deps** (3 only):

```bash
npm ls --depth=0
# eslint-clone@1.0.0
#   astring@1.8.6  — ESTree → code
#   chalk@5.3.0    — terminal colors (ESM-only)
#   espree@10.0.1  — parser (wraps acorn@8.11.3)
```

---

## 3. 30-Second Demo (Happy Path)

```bash
# 1) Inspect the fixture — deliberately broken JS
cat target/error.js

# output (435 B, 22 LOC):
# var text = "Hello World" + "! :D";
# var neverAssigned = {};
# neverAssigned.name = "Samuel Ricardo";
# var tobeReassigned = {};
# tobeReassigned = { name: "ana" };
# ... (see target/error.js)

# 2) Lint it
node src/index.js --file target/error.js

# → stderr (7 errors today — see Bugs page):
# Error:  use single quotes instead of double quotes
# target/error.js:1:12
# Error:  use single quotes instead of double quotes
# target/error.js:1:28
# ... ×7 total
# → stdout:
# Linting completed with 7 errors.
# Code fixed and saved at ./error.linted.js successfully!

# 3) Inspect the artifact (lossy today — comments gone, quotes still ")
cat error.linted.js
# var text = "Hello World" + "! :D";   ← still var, still "
# var neverAssigned = {};
# ...
# let result = test.split(",").map(letter => letter.toUpperCase()).join(".");
```

**After P0 fixes (Horizon 0 — 1-2 d):** expect **10 errors** (7 quotes + 3 `var`) and `error.linted.js` with `const`/`let` + `'` + comments preserved — see [`rules.md`](./rules.md) and [`roadmap.md`](./roadmap.md).

---

## 4. CLI Reference

### 4.1 Current Interface (v1.0.0)

```bash
node src/index.js --file <path>
node src/index.js -f <path>     # ⚠️ BROKEN today: parseArgs alias vs short (B12) — use --file until H0
```

| Flag | Type | Required | Description | Status |
|------|------|----------|-------------|--------|
| `--file` | string | ✅ | Path to JS file to lint | Works |
| `-f` | alias for `--file` | — | Short form | 🔴 Bug — use `--file` |
| `--help` | — | — | Show help | 🔴 Not implemented |
| `--version` | — | — | Show version | 🔴 Not implemented |

**Behavior:**

- Reads `<path>` via `fs.readFileSync(utf8)`
- Parses with `espree.parse(code, {ecmaVersion:2024, loc:true, sourceType:"module"})`
- Traverses, reports via `Reporter`, codegens via `astring.generate`, writes `process.cwd()/<basename>.linted.js`
- Exit code: **always 0** today (cannot gate CI) → will be `1` on lint errors / `2` on crash after fix

### 4.2 Error Handling (current gaps → post-fix)

| Input | Today | After H0 |
|-------|-------|----------|
| `node src/index.js` (no file) | `ReferenceError: chalk is not defined` (B01) | `Error: Please provide valid file path --file` (red, exit 1) |
| `--file not-exist.js` | Raw `ENOENT` stack | `ENOENT: no such file ...` (red, exit 2) |
| Malformed JS `var a =` | Raw `SyntaxError` stack | `Parse error at 1:7` (red, exit 1) |
| Empty file `""` | 0 errors (untested) | 0 errors, empty `.linted.js`, exit 0 |
| Very large file | Sync I/O, may OOM | Size guard + streaming |

### 4.3 npm Scripts

```json
{
  "lint":  "eslint-clone --file target/error.js",
  "start": "node src/index.js --file target/error.js",
  "test":  "echo \"Error: no test specified\" && exit 1"
}
```

```bash
npm run lint   # ⚠️ requires global link: `npm link` or use `node src/index.js`
npm start      # runs fixture
npm test       # placeholder — fails by design until harness lands (see testing.md)
```

**Planned (H1):**

```json
{
  "test": "vitest run --coverage",
  "test:watch": "vitest",
  "test:node": "node --test --test-coverage test/**/*.test.js",
  "bench": "vitest bench"
}
```

---

## 5. Docker (Atlas)

```bash
docker build -t eslint-clone:1.0.0 .
docker run --rm -v %cd%:/work -w /work eslint-clone --file target/error.js
docker run --rm eslint-clone --help   # after H0
```

See [`deployment.md`](./deployment.md) for multi-stage Alpine, non-root `appuser`, `tini`, layer cache.

---

## 6. Troubleshooting

| Symptom | Cause | Fix |
|---------|-------|-----|
| `ReferenceError: chalk is not defined` | Missing `import chalk` in `src/index.js` (B01) | Add `import chalk from "chalk"` top of `src/index.js` |
| `-f` says unknown option | `parseArgs` uses `alias` not `short` (B12) | Change to `short:"f"` or use `--file` |
| `var` never becomes `const` | Hook `variableDeclaration` lowercase (B02) | Rename to `VariableDeclaration` |
| Quotes still `"` after lint | `astring` re-emits `"` (B03) | Mutate `node.raw` or switch to `recast` |
| `error.linted.js` in wrong folder | `path.basename(..., ".js")` + `process.cwd()` flat | Use `path.parse` + `--out` flag (H1) |
| `C:\` path sort mis-ordered | `split(":").slice(1)` NaN | Use `slice(-2)` or store numeric `line/col` |

More: [`analysis/quality-report.md`](./analysis/quality-report.md) §4 + [`analysis/code-review.md`](./analysis/code-review.md) §3

---

## 7. Next Steps

- **Learn the rules:** [`rules.md`](./rules.md) — 2 synthetic rules with before/after + edge cases
- **Understand architecture:** [`architecture.md`](./architecture.md) — C4 diagrams, state machine
- **Run tests (after H1):** [`testing.md`](./testing.md) — 58 master cases
- **See roadmap:** [`roadmap.md`](./roadmap.md) — H0 fix-fix-freeze vs H3 embed decision

*Tip: Open `src/syntaxTreeProcessor.js` in your editor — 147 LOC, one God class you can read in one sitting. The best teaching artifact in the repo.*
