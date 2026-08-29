# ADR-006 — Scope Cut: No Config, No Plugin/Rule Registry, No Separation of Linter Counter Fixer

| Field | Value |
|-------|-------|
| **Status** | **Accepted (intentional scope cut) → Evolve** |
| **Date** | 2024-03-30 (project init `72baae6`) · Reviewed 2026-08-29 |
| **Deciders** | Samuel Ricardo, Wilson |
| **Scope** | Whole repo — absence of `.eslintrc`, `rules/`, `plugins`, `fixer` boundaries |

## Context

Real ESLint's power is **extensibility**: `eslint.config.js` (flat config), `plugins`, `rules` with `meta.fixable`, `context.report()`, `fixer` transactional edits, `overrides`, `extends`, `parserOptions`. This is 20k+ LOC.

For a pedagogical clone, must decide: build plugin system or hard-code 2 rules (`single-quote`, `prefer-const/let`)? Constraints: 16 commits, single author, 238 LOC, no tests.

Question: Do we need inversion of control (Rule registry) or is hard-coded `SyntaxTreeProcessor` sufficient for demo?

## Decision

**Intentionally cut scope to zero config / no plugin system:**

- No `.eslintrc` / `eslint-clone.config.js`, no cascading config, no `extends`.
- No `Rule` interface; rules are private methods `#handleLiteral`, `#handleExpressionStatement`, `#checkDeclarationsThatNeverChanged`.
- No separation of **Linter** (diagnostics) vs **Fixer** (mutations) vs **Formatter** (output) — all collapsed:

```
index.js (orchestrator+parser) → SyntaxTreeProcessor (lint+fix) → Reporter (format+codegen+write)
```

- No `context` object; rules directly call `this.#storeError` + `node.kind = "const"` mutation.
- No severity (`off/warn/error`), no `--fix` flag (always fixes), no `--fix-dry-run`.

## Consequences

### Positive

- **Shipped fast:** 238 LOC, 16 commits, demoable `target/error.js` → `error.linted.js` in 2 weeks.
- **Simple mental model:** One class, one traversal, no indirection. Learner can read `syntaxTreeProcessor.js` top-to-bottom.
- **No config loader complexity:** No FS glob for `eslint.config.js`, no `cosmiconfig`, no validation schema.

### Negative

- **Zero extensibility (O/C violation):** Adding a 3rd rule (e.g., `no-console`, `semi`, `prefer-template`) requires *opening* `SyntaxTreeProcessor` for modification, editing `#traverse` hook map and adding handler method. No `defineRule()` API.
- **Violation of Single Responsibility:** `SyntaxTreeProcessor` is God object (traversal engine + 2 rules + fixer + state). Real separation:

```
Traverser → RuleEngine (Rule[]) → Linter (diagnostics) → Fixer (edits) → Printer
```

Currently all in one.

- **Fix as side-effect:** Mutation during lint violates Command-Query Separation (CQS) → `process(ast)` both returns `errors` and mutates `ast` via shared reference. No transactional safety: if fix crashes midway, `ast` is half-mutated.

- **No severity / enable/disable:** Cannot suppress rule for line (`eslint-disable-next-line`), cannot run lint without fix.

- **Hard-coded messages:** `#messages.singleQuote = () => "use single quotes"` — no i18n, no ruleId, no `messageId`.

- **Untestable in isolation:** Rules are private `#` fields, not exported; `RuleTester` cannot instantiate `SingleQuoteRule` alone.

- **Comparison gap:**

| Feature | Real ESLint | Clone |
|---------|-------------|-------|
| Rule definition | `export default {meta, create(context)}` | `private #handleX` |
| Enablement | `rules: {"quotes": ["error","single"]}` | Always on, no toggle |
| Fix | `fix: fixer => fixer.replaceText()` transactional | `node.kind = "let"` direct |
| Config cascade | `eslint.config.js` per directory | None |
| Plugins | `npm install eslint-plugin-react` | Impossible |

## Trade-offs Explicit

| Dimension | No config (chosen) | Full Rule registry (alt) |
|-----------|-------------------|--------------------------|
| **Time to demo** | ✅ Days | 🔴 Weeks |
| **Extensibility** | 🔴 Zero | ✅ Add rules via plugin |
| **Maintainability** | 🔴 God object | ✅ Small Rule units |
| **Correctness** | 🟡 One fix path | ✅ Tx fixes |
| **Learning value** | ✅ Minimal to grasp | 🟡 More indirection for learner |

**Simplicity wins for demo** — but this is the single largest architectural ceiling. The clone cannot scale beyond 2 rules without redesign.

## Alternatives Considered

1. **Minimal Rule registry (deferred):** Define:

```ts
interface Rule {
  id: string;
  meta: { fixable?: string };
  create(ctx: Context): { [nodeType:string]: (node: Node) => void };
}
class SingleQuoteRule implements Rule { create(ctx){ return { Literal(node){ if(node.raw.includes('"')) ctx.report(node, "...", fix) } } } }
```

Register `rules: [new SingleQuoteRule(), new PreferConstRule()]`. Rejected for LOC budget.

2. **Split Fixer:** Collect `fixes: Fix[]` during `ctx.report({fix})`, then `Fixer.apply(source, fixes)`. Rejected — requires `range` tracking (needs `espree` `range:true`).

3. **Flat config stub:** `eslint-clone.config.js` with `export default {rules:{'quotes':'error'}}`. Rejected — premature.

## Recommendation (Wilson — Evolution Path)

- **Phase 1 (no break):** Keep hard-coded but document as debt in `architecture.md` §11. Add `Rule` interface stub without implementing loader.

- **Phase 2 (refactor):** Introduce Rule seam incrementally without breaking CLI:

```ts
// src/rules/singleQuote.js
export const singleQuoteRule = {
  id: "single-quote",
  create(ctx){ return { Literal(node){ /* use ctx.report */ } } }
};

// src/syntaxTreeProcessor.js — compose
#rules = [singleQuoteRule.create(this.ctx), preferConstRule.create(this.ctx)]
#traverse uses merged visitor map.
```

- **Phase 3:** Add `defineConfig`, `plugins`, `fix` vs `lint` separation, `--fix` flag.

**Gate:** Do **not** add 3rd rule before this split — otherwise debt compounds.

## References

- Real ESLint `Linter` → `Rules` → `SourceCode` architecture.
- `src/syntaxTreeProcessor.js` God object 147 LOC with `#stages`, `#variableKinds`, `#messages` all private but Rule-specific.
- `architecture.md` §5 Module Boundaries, §12 Comparison table.

---

*ADR-006 — Wilson: “Simplicity beats innovation” holds — cutting plugin system was correct for 238 LOC demo, but it is now the bottleneck. Explicitly own the debt and plan seam before feature #3.*
