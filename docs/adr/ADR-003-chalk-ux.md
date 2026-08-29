# ADR-003 — Terminal Styling: `chalk` 5.3.0 (ESM-only)

| Field | Value |
|-------|-------|
| **Status** | **Accepted — Bug to fix** |
| **Date** | 2024-03-30 (`671fa67` add dep chalk) · Reviewed 2026-08-29 |
| **Deciders** | Samuel Ricardo, Wilson |
| **Scope** | `src/reporter.js` (chalk import ok), `src/index.js:20` (missing import) |

## Context

CLI UX requires colored diagnostics (`red` errors, `gray` locations, `green` success, `yellow` path). Node `console` has no colors. Options:

- `chalk@5.3.0` — most popular, ESM-only since v5, 5.3.0 supports `chalk.red()`, chainable.
- `picocolors` — tiny (~2k), CJS+ESM, faster, no chain.
- `kleur` — similar tiny.
- No dep — manual ANSI `\x1b[31m`.

Constraint: Project is `type:module` ESM, Node 25.4.0, so ESM-only chalk is acceptable. Want expressive `chalk.red("Error:")` without manual codes.

## Decision

**Use `chalk@5.3.0` for all terminal formatting.**

- `src/reporter.js:1` — `import chalk from "chalk"` correct.
- `src/reporter.js:16-20` — `chalk.red`, `chalk.gray`, `chalk.green`, `chalk.yellow` used for error lines and summary.
- `src/index.js:20` — **uses `chalk.red` but missing import** → `ReferenceError` on error path.

## Consequences

### Positive

- **DX:** One-liner `chalk.red("Error: ")+message` vs ANSI escape math.
- **ESM native:** Aligns with `type:module`; no interop shim.
- **Chainable:** `chalk.green("\nLinting...")` ready for future `chalk.bold`.

### Negative

- **ESM-only breakage:** `chalk@5` cannot be `require()`’d from CJS; if tool ever transpiled to CJS or consumed as library, import fails. Alternatives `picocolors` are CJS-safe.
- **Missing import bug (P0 B01):** `src/index.js` catch block calls `chalk.red` without `import chalk from "chalk"` → reference error masks original “no file provided” error. Demonstrates lack of linting/test coverage (ironic for linter).
- **Hard-coded `console` + `chalk`:** `Reporter.report` directly calls `console.error` + `chalk`; untestable without `spyOn(console)` or injecting `logger` port. ESLint uses pluggable `formatters`.
- **Performance negligible:** chalk is not hot path; overhead irrelevant.

## Trade-offs Explicit

| Dimension | chalk@5 (chosen) | picocolors (alt) | No dep ANSI (alt) |
|-----------|------------------|------------------|-------------------|
| **Ergonomics** | ✅ `chalk.red()` chainable | 🟡 `pc.red()` similar | 🔴 `\x1b[31m` manual |
| **Bundle** | 🟡 ~40k | ✅ ~2k tiny | ✅ 0 |
| **Compat** | 🔴 ESM-only | ✅ ESM+CJS | ✅ universal |
| **Maintenance** | ✅ Active 5.3.0 | ✅ Active | ✅ none |
| **Testability** | 🔴 Hard-coded | 🔴 Same | 🔴 Same |

**Simplicity vs Compatibility:** `chalk` ergonomics wins for demo; compatibility cost is real but deferred because project is ESM-only and CLI-only.

## Alternatives Considered

1. **`picocolors`:** Would be ideal for zero-overhead, CJS-safe, 10× smaller. Rejected only due to familiarity with `chalk` in `package.json` initial commit `671fa67`.
2. **No dep:** Manual ANSI would remove dep but add string noise, no win.

## Recommendation (Wilson)

- **Fix P0:** Add `import chalk from "chalk"` to `src/index.js:5`.
- **Decouple:** Inject `logger` and `styler`:

```ts
interface Formatter { error(msg:string, loc:string):string; success(n:number):string }
class ChalkFormatter implements Formatter { ... }
Reporter.report({errors, ast, outputPath, logger:console, formatter:new ChalkFormatter()})
```

This enables `NoColorFormatter` for `--no-color` and JSON formatter later.

- **Future:** Consider `picocolors` if ever publishing as reusable lib or supporting `require()`.

## References

- `chalk@5.3.0` is ESM-only — breaking change from v4 CJS.
- `src/index.js:20` bug proves need for `npm run lint` self-check (dogfooding).
- Real ESLint `formatters/stylish.js` pluggable pattern.

---

*ADR-003 — Wilson: Security-by-design note — `chalk` has no security surface, but `console` leakage of absolute paths is info disclosure (see architecture.md §10).*
