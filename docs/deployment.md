# 🚀 Deployment & DevOps — eslint-clone

> **Owner:** Atlas-DevOps · **Date:** 2026-08-29 · **Node pin:** `22.17.0 LTS` (`.nvmrc`) · **Status:** DRAFT  
> **Principle:** *Reversibility first. Blast radius before speed. Provenance before publication.*

---

## 0. Executive — DORA in One Table

| Metric | Now (v1.0.0) | Target (H1) | Gate |
|--------|--------------|-------------|------|
| **Deploy frequency** | manual `npm publish` | tag → OIDC provenance publish | `release.yml` |
| **Lead time** | minutes (no CI gate) | <10 min CI | `ci.yml` |
| **Change failure rate** | unknown (exit 0 always) | <15% | exit-code fix |
| **MTTR** | manual debug, no rollback | <1 h via `npm deprecate` + tag | release runbook |
| **Supply-chain** | `npm audit` clean but no gate | SBOM (CycloneDX) + Sigstore provenance | `release.yml` |

---

## 1. Build & Package Analysis

| Field | Value | Verdict |
|-------|-------|---------|
| `"type"` | `"module"` (ESM) | ✅ correct |
| `"main"` | `"index.js"` | 🔴 Bug — should be `"src/index.js"` |
| `"bin"` | `{ "eslint-clone": "src/index.js" }` | 🟠 Broken — no `#!/usr/bin/env node` shebang |
| `"engines"` | missing | 🔴 Missing — `espree@10.0.1` requires `^18.18 \|\| ^20.9 \|\| >=21.1` |
| `"files"` | missing | 🔴 Missing — `npm pack --dry-run` leaks `274.6 kB` |
| `"scripts.test"` | `echo "Error: no test specified" && exit 1` | 🔴 Placeholder |

```bash
npm pack --dry-run   # leaks docs/adr? -> FAIL until files: allowlist added
npm audit            # 0 vulns clean
npm outdated         # astring 1.8.6→1.9.0, chalk 5.3→5.6.2, espree 10.0.1→10.4.0
```

### Publish Readiness Checklist

- [ ] Add `#!/usr/bin/env node` + `chmod +x`
- [ ] Fix `package.json`: `engines`, `files`, `main`, scripts
- [ ] `npm pack --dry-run` only `src/`, `README.md`, `LICENSE`
- [ ] `npm audit --audit-level=moderate` passes
- [ ] `.npmrc` `provenance=true` + `engine-strict=true`
- [ ] Tag `v*.*.*` → dry-run → approve → publish

---

## 2. CI/CD — Gaps → Remediation

### Gap Summary

| Gap | Severity |
|-----|----------|
| **No pipeline**, no branch protection | P0 |
| `test` = `exit 1` | P0 |
| Always `exit 0` even with errors | P1 |
| No audit/provenance/SBOM | P1 |
| Missing shebang | P0 |

### CI Pipeline (`.github/workflows/ci.yml`)

**3-matrix:** `18.18.0` · `20.19.0` · `22.17.0`, `ubuntu-latest`, `fail-fast:false`.

Steps: `npm ci` → shebang gate → `node --check src/*.js` → `npm test` → smoke `node src/index.js --file target/error.js` → `npm audit` → `npm pack --dry-run` leak check → artifact `error.linted.js`. Aggregator `ci-success` for branch protection.

See full 131-line file in repo.

### Release Pipeline (`.github/workflows/release.yml`)

Triggers: tag `v*.*.*` + `workflow_dispatch` dry-run, version-mismatch gate, OIDC provenance, SBOM CycloneDX, `environment: npm-publish` approval.

```yaml
on: { push: { tags: ["v*.*.*"] }, workflow_dispatch: { inputs: { dryRun: {type:boolean, default:true} } } }
permissions: { contents: write, id-token: write }
jobs:
  publish:
    environment: npm-publish
    steps:
      - uses: actions/checkout@v4
      - uses: actions/setup-node@v4
      - run: npm ci
      - run: npm audit --audit-level=moderate
      - run: npm run test
      - run: test "$(node -p \"require('./package.json').version\")" == "${GITHUB_REF#refs/tags/v}"
      - run: npm publish --provenance --dry-run
      - uses: CycloneDX/gh-node-module-bom@v1
```

---

## 3. Security & Supply Chain

| Area | Now | Hardened |
|------|-----|----------|
| Audit | 0 vulns but no gate | `npm audit` in `ci.yml` |
| Outdated | 3 deps behind | `npm outdated` + Dependabot weekly grouped |
| Provenance | none | `npm publish --provenance` (Sigstore) |
| SBOM | none | CycloneDX attached to Release |
| .npmrc | provisioned | `engine-strict=true` `provenance=true` |
| Container CVE | `node:22-alpine` latest | `ARG NODE_VERSION=22.17.0` + non-root `appuser` + `tini` |

```ini
# .npmrc
engine-strict=true
provenance=true
audit-level=moderate
```

```yaml
# .github/dependabot.yml
version: 2
updates:
  - { package-ecosystem: npm, directory: "/", schedule: {interval: weekly} }
  - { package-ecosystem: docker, directory: "/", schedule: {interval: weekly} }
  - { package-ecosystem: github-actions, directory: "/", schedule: {interval: weekly} }
```

---

## 4. Observability & CI Contract

| Condition | ESLint | Clone today | After Fix |
|-----------|--------|-------------|-----------|
| No errors | 0 | 0 | 0 |
| Lint errors | 1 | **0** → blind | `process.exitCode=1` |
| Missing arg | 2 | `ReferenceError: chalk` | 1 friendly |
| File not found | 2 | raw stack | 2 + `chalk.red` |
| EACCES write | 2 | raw stack + false success | 2 + atomic error |

Fix: `if(errors.length) process.exitCode=1` + `try/catch` I/O.

---

## 5. Container — Multi-Stage Alpine

```dockerfile
# syntax=docker/dockerfile:1.7
ARG NODE_VERSION=22.17.0
FROM node:${NODE_VERSION}-alpine AS deps
WORKDIR /app
COPY package.json package-lock.json ./
RUN npm ci --omit=dev --ignore-scripts && npm cache clean --force
FROM node:${NODE_VERSION}-alpine AS runtime
WORKDIR /app
RUN addgroup -S appgroup && adduser -S appuser -G appgroup
RUN apk add --no-cache tini
COPY --from=deps /app/node_modules ./node_modules
COPY src ./src
COPY package.json ./
RUN chmod +x src/index.js && node --check src/index.js
USER appuser
ENTRYPOINT ["/sbin/tini","--","node","src/index.js"]
CMD ["--help"]
```

```bash
docker build -t eslint-clone:1.0.0 .
docker run --rm -v %cd%:/work -w /work eslint-clone --file target/error.js
```

---

## 6. Remediation Patches

**`src/index.js` top (P0):**

```js
#!/usr/bin/env node
import chalk from "chalk";
import { parseArgs } from "node:util";
// use short:"f" not alias:"f"
// guard: if(import.meta.url !== `file://${process.argv[1]}`) export {main}
```

**`package.json`:**

```json
{
  "engines": { "node": ">=18.18.0" },
  "engineStrict": true,
  "files": ["src/", "README.md", "LICENSE"],
  "main": "src/index.js",
  "scripts": {
    "test": "vitest run --coverage",
    "test:watch": "vitest",
    "lint": "eslint .",
    "audit": "npm audit --audit-level=moderate"
  }
}
```

**Then:** `npm ci && npm run audit && node src/index.js --file target/error.js` — expect 10 errors after full P0 fix.

---

## 7. Verification

| Check | Command | Expect |
|-------|---------|--------|
| CI green | `git push` → GH Actions | 3 green + artifact |
| Pack clean | `npm pack --dry-run` | No `docs/adr` leak |
| Container | `docker build -t test .` | PASS |
| Provenance | `git tag v1.1.0-teaching && git push --tags` | dry-run success |
| Audit+SBOM | `npm audit` + SBOM | 0 mod+, CycloneDX attached |

*Provisioned: `.github/workflows/ci.yml` 131 lines, `release.yml`, `Dockerfile`, `.nvmrc 22.17.0`, `.npmrc`, `.github/dependabot.yml`.*

