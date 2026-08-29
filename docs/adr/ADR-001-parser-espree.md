# ADR-001 — Parser Selection: `espree` (ESTree) Hard-Coded

| Field | Value |
|-------|-------|
| **Status** | **Accepted → Review** (post-bug analysis) |
| **Date** | 2024-03-30 (commit `1d5cbc8` add dep spree) · Reviewed 2026-08-29 |
| **Deciders** | Samuel Ricardo (author), Wilson (reviewer) |
| **Scope** | `src/index.js:33-37` — `espree.parse(code, {ecmaVersion:2024, loc:true, sourceType:"module"})` |

## Context

The linter requires JS → AST parsing to implement rules statically. Options in Node ecosystem:

- `espree` (ESLint's parser, wraps `acorn` + `acorn-jsx` + `eslint-visitor-keys`) — ESTree compliant, 28k cjs, supports latest ECMAScript via `ecmaVersion`.
- `acorn` directly — lighter, faster, zero wrapper overhead.
- `@babel/parser` — supports JSX, TS, Flow, experimental, but heavier, different AST shape (needs `babel-traverse`).
- `meriyah` — fastest, ESTree, but less battle-tested in ESLint context.

Project constraint: pedagogical clone, minimal deps, should behave like ESLint for subset. Need `loc` for error locations and `raw` for quote detection (espree provides `Literal.raw`).

## Decision

**Choose `espree@10.0.1` as sole parser, hard-coded in `src/index.js` with options:**

```js
espree.parse(code, { ecmaVersion: 2024, loc: true, sourceType: "module" })
```

No parser abstraction, no `parserOptions` config, no dynamic `require(parserPath)`.

## Consequences

### Positive

- **ESLint fidelity:** Same AST shape as ESLint → rules portable, visitor keys reuse.
- **Loc built-in:** `node.loc.start` used for error sorting/reporting without extra work.
- **Raw field:** `node.raw` includes original quoting (`"Hello"` vs `'Hello'`) enabling single-quote rule.
- **Zero config:** `ecmaVersion:2024` auto-supports latest syntax without user config.

### Negative

- **Lock-in:** `src/syntaxTreeProcessor.js:30` checks `node.raw.includes('"')` — relies on espree-specific `raw` shape. `acorn` raw differs in edge cases (template literals). Swapping parser requires touching rule code.
- **Bundle weight:** Pulls transitive `acorn@8.11.3`, `acorn-jsx`, `eslint-visitor-keys` anyway → if we use `acorn` directly we'd still have same tree.
- **No TS/JSX:** `sourceType:"module"` fails on JSX (`<App/>`) → `SyntaxError` crash with no graceful handler (see B01).
- **No `comment`/`tokens`:** `espree` called without `comment:true`, `tokens:true` → `Reporter` via `astring` loses comments (see D08). Lossy round-trip.

## Trade-offs Explicit

| Dimension | espree (chosen) | acorn (alternative) | @babel/parser (alternative) |
|-----------|-----------------|---------------------|-----------------------------|
| **Correctness for ESLint clone** | ✅ Best — ESLint native | 🟡 Similar but `raw` edge diff | 🔴 Different AST, needs adaptor |
| **Performance** | 🟡 28k cjs, wraps acorn → +~5% overhead | ✅ Fastest ESTree | 🔴 Heaviest |
| **Features** | ✅ Up-to-date ES2024, JSX via flag | ✅ Similar | ✅ TS/JSX native |
| **Simplicity** | ✅ 1 dep, no config | ✅ 1 dep, lighter | 🔴 Heavy + plugins |
| **Future extensibility** | 🔴 Hard-coded, no swap | 🔴 Same | 🟡 Could add TS later if babel |

**Verdict:** Simplicity wins for 238 LOC demo; correctness trade-off acceptable *only* if parser is abstracted behind port later.

## Alternatives Considered

1. **Acorn directly:** Rejected — espree is acorn + ESLint visitor keys + JSX; no net gain, and loses `eslint-visitor-keys` integration ESLint expects. If we later add scope manager, espree is required.
2. **@babel/parser:** Rejected — overkill for 2 rules, introduces `@babel/traverse` + `@babel/types`, AST not ESTree → `astring` incompatible.
3. **Abstract `Parser` port:** Considered but deferred — would add `IParser {parse(code): AST}` interface, but premature for single parser usage.

## Recommendation (Wilson)

- **Short-term:** Keep `espree`, but extract:

```ts
// src/parser/ESPreeAdapter.ts
export interface Parser { parse(code:string, opts:ParserOptions): Program }
export class EspreeParser implements Parser {
  parse(code) { return espree.parse(code, {ecmaVersion:2024, loc:true, range:true, comment:true, tokens:true, sourceType:"module"}) }
}
```

- **Enable** `comment:true, range:true, tokens:true` so `astring` or `recast` can preserve comments.
- Add `try/catch` around `parse` → map `SyntaxError` to diagnostic, don't crash.

## References

- `espree@10.0.1` README, `lib/espree.js` 6.6k LOC wrapper.
- `eslint-visitor-keys@3.4.3` used by `espree` but *not* used by clone's hand-rolled traversal (gap).
- Real ESLint `Linter.defineParser()` pattern.

---

*ADR-001 — Wilson review: Simplicity beats extensibility for demo, but parser lock-in must be behind port before rule #3.*
