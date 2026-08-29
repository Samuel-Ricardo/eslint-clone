# ADR-002 — Code Generation: `astring` (ESTree → Source)

| Field | Value |
|-------|-------|
| **Status** | **Accepted → Re-evaluate** (lossy) |
| **Date** | 2024-03-30 (add dep astring) · Reviewed 2026-08-29 |
| **Deciders** | Samuel Ricardo, Wilson |
| **Scope** | `src/reporter.js:21` — `astring.generate(ast)` → `fs.writeFileSync` |

## Context

After linting, the tool *fixes* the AST in place (`node.kind = "const"`). To persist fixes, AST must be regenerated to source text. Options:

- `astring@1.8.6` — minimal ESTree generator, no formatting preservation, ~10k LOC.
- `escodegen` — legacy, heavier, similar lossy.
- `recast` — preserves original formatting + comments by patching, uses `ast` + `original code`.
- `@babel/generator` — requires Babel AST, not ESTree → needs conversion.

Constraint: Must work with `espree` ESTree AST without transforms; zero-config demo.

## Decision

**Use `astring` for codegen, single line in `Reporter`:**

```js
const updatedCode = astring.generate(ast);
fs.writeFileSync(outputFilePath, updatedCode, "utf-8");
```

No `options`, no comment handling, no source maps.

## Consequences

### Positive

- **Minimal dep:** Tiny, fast, no peers, ESM/CJS dual.
- **Correct for ESTree:** Handles `Program`, `VariableDeclaration.kind` mutation correctly → `var`→`const`/`let` reflected in output (if hook bug fixed).
- **Deterministic:** Always produces semicolons, consistent brackets.

### Negative

- **Comment stripping:** `astring` without `comments:true` + without `espree` `comment:true` drops all `//` and `/* */`. Verified: `target/error.js` has 4 `// text = "123"` lines → `error.linted.js` loses them. Data loss.
- **Quote normalization:** `astring` defaults to `"` double quotes (checks `JSON.stringify(value)`). So even if rule reports `single-quote`, generated code *re-introduces* double quotes → **fix inconsistency** (B03). No mutation of `Literal.raw` is performed in `STP`.
- **Formatting loss:** Original indent, blank lines, `chain` formatting (`let result = test.split(",").map(...).join(".")`) collapsed to single line (seen in `error.linted.js` last line). Not idempotent vs original style.
- **No fix ranges:** `astring` regenerates whole file; cannot do patch-style minimal diff. Real ESLint's `SourceCodeFixer` edits only flagged ranges atomically.

## Trade-offs Explicit

| Dimension | astring (chosen) | recast (alternative) | escodegen (alternative) |
|-----------|------------------|----------------------|-------------------------|
| **Fidelity** | 🔴 Lossy (comments, fmt) | ✅ Preserves formatting | 🔴 Lossy |
| **Fix correctness (quotes)** | 🔴 Re-introduces `"` | ✅ Keeps original `'` if `raw` preserved | 🔴 Same |
| **Deps/plumbing** | ✅ Zero config | 🔴 Needs `originalCode` + `toks` | ✅ Similar |
| **Bundle** | ✅ Tiny | 🟡 Larger (parser inside) | 🟡 Larger |
| **Perf** | ✅ O(n) fast | 🟡 Slower (diff) | ✅ Fast |

**Simplicity vs Fidelity trade-off:** For 52 LOC demo, `astring` simplicity wins, but at cost of **user-visible data loss** (comments) and broken rule.

## Alternatives Considered

1. **`recast`:** Ideal for fixer — `recast.print(ast)` with original source retains comments & minimal diff; but requires passing `code` to printer and using `recast.parse` vs `espree`. Could still use `espree` + `recast` hybrid but adds dep.
2. **`escodegen` with `format.quotes="single"`:** Would fix quote normalization but still lossy on comments.
3. **Manual text patch:** Build `fixes[]: {range:[start,end], text}` and apply via `applyFixes(source, fixes)` — matches ESLint, minimal diff, but more LOC.

## Recommendation (Wilson)

- **Immediate (fix B03):** Mutate `Literal` `raw` and `value` handling:

```js
#handleLiteral(node) {
  if (node.raw?.includes('"')) {
    this.#storeError(...);
    node.raw = `'${node.value.replace(/'/g, "\\'")}'`; // naive fix
  }
}
```

Or configure `astring`: `astring.generate(ast, { comments:true })` + enable `espree comment:true` & attach via `astring` `comments` plugin (needs `ast.comments`).

- **Strategic:** Replace `astring` with **range-based fixer** — don't regenerate whole file. Collect fixes during traversal, apply transactionally:

```ts
fixes.sort((a,b)=>b.range[0]-a.range[0]).forEach(f=> source = source.slice(0,f.range[0]) + f.text + source.slice(f.range[1]));
```

- **Decision:** Keep `astring` for now if comment loss is acceptable; mark ADR as **Re-evaluate before prod**.

## References

- `astring` README: “Simple and fast ESTree code generator”.
- `error.linted.js` diff proves comment loss and formatting collapse.
- Real ESLint `SourceCodeFixer` (lib/linter/source-code-fixer.js).

---

*ADR-002 — Wilson: Proven vs bleeding-edge → `astring` is proven minimal, but lossy regeneration is architectural debt for a fixer.*
