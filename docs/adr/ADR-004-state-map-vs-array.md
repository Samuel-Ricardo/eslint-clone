# ADR-004 — State Stores: `Map` vs `Array` / `Object` for Errors & Variables

| Field | Value |
|-------|-------|
| **Status** | **Accepted → Amend (partially flawed)** |
| **Date** | 2024-03-30 (initial `SyntaxTreeProcessor` commits `c4e4ee8` error store, `66d21b9` declaration) · Reviewed 2026-08-29 |
| **Deciders** | Samuel Ricardo, Wilson |
| **Scope** | `src/syntaxTreeProcessor.js:3-4` — `#errors = new Map()`, `#variables = new Map()` |

## Context

During traversal, need to store:

- **Errors:** list of `{message, errorLocation}` for reporting, sorted by line:col.
- **Variables:** mapping `name → {originalKind, stage, nodeDeclaration}` for later inference `var`→`let`/`const`.

Options:

- `Map<string, Meta>` — key dedup, O(1) lookup, preserves insertion order, ES6.
- `Array<Error>` — simple push, preserves all, dedup manual, needs `find`.
- `Object<string, Meta>` — hash, but prototype pollution risk, no ordering guarantee pre-ES2015.
- `Set` — membership only.

Constraint: Need dedup for same-location errors? Need O(1) variable lookup by name (traversal inner loop). Want modern idiomatic JS.

## Decision

**Use `Map` for both stores:**

```js
#errors = new Map();       // key: "file:line:col" string, value: {message, errorLocation}
#variables = new Map();    // key: identifier name, value: {originalKind, stage, nodeDeclaration}
```

- `#storeError(message, loc)` → `errorLocation = "${filePath}:${line}:${column+1}"`, then `Map.set(location, {message, errorLocation})`.
- `#variables.set(declaration.id.name, {originalKind, stage, nodeDeclaration})`.

Return: `return [...this.#errors.values()]` in `process()`.

## Consequences

### Positive

- **Variable lookup O(1):** `#handleExpressionStatement` does `has(varName)` → fast for large files.
- **Dedup by construction:** `Map` prevents duplicate errors at same location (if same `raw` visited twice via `for..in` over `loc`? Actually dedup is accidental benefit).
- **Modern idiomatic:** `Map` iteration `[...values()]` clean.

### Negative

- **`#errors` Map loses multi-errors per location:** If two rules report at same `file:line:col` (e.g., `var`→`const` + `single-quote` on same line's declaration), second `set` overwrites first. Array would preserve both. **Correctness flaw** for future multi-rule expansion.
- **String key fragility:** `errorLocation` built via `${filePath}:${line}:${column+1}` — if `filePath` itself contains `:`, split in `Reporter.sort` fails (see D02). Array with `{line,column}` numeric fields would be robust.
- **`#variables` Map keyed by bare name fails shadow scopes:** `var x = 1; function f(){ var x = 2; x = 3; }` → both `x` collide to single Map entry → wrong `const`/`let` inference. Real ESLint uses `eslint-scope` scope manager with `Scope` → `Variable` per scope, not global Map.
- **Stores shared `nodeDeclaration` ref:** For `var a=1, b=2`, loop does `set(a, {node})` and `set(b, {node})` same `node` ref → mutating `node.kind` affects both declarators atomically (works by luck, but semantically wrong if each declarator needs independent kind).
- **No eviction:** `#errors` and `#variables` live for lifetime of `SyntaxTreeProcessor` instance; if reused for multiple files (future batch mode), leakage.

## Trade-offs Explicit

| Dimension | Map (chosen) | Array (alternative) | Object (alt) |
|-----------|--------------|---------------------|--------------|
| **Dedup** | ✅ Auto by key | 🔴 Manual dedup | ✅ By key |
| **Multi-error per loc** | 🔴 Loses (overwrite) | ✅ Preserves all | 🔴 Same loss |
| **Lookup speed** | ✅ O(1) by name | 🔴 O(n) find | ✅ O(1) |
| **Scope correctness** | 🔴 Global name only | 🔴 Same | 🔴 Same |
| **Ordering** | ✅ Insertion order | ✅ Insertion order | 🟡 Engine-dependent (but ES2015 ordered) |
| **Prot. Pollution** | ✅ Safe | ✅ Safe | 🔴 Risk if `__proto__` name |

## Alternatives Considered

1. **`Array<Error>`:** Simpler, preserves all diagnostics. Would require `sort` still, but dedup if needed could be `Map` for dedup view + `Array` for storage (hybrid).
2. **`Object`:** Rejected — `Map` is safer for arbitrary string keys (names like `__proto__`, `constructor`).
3. **Scoped Map:** `Map<scopeId, Map<name, Meta>>` to handle shadowing — deferred as not needed for single-scope demo `target/error.js`.

## Recommendation (Wilson)

- **Immediate:** Change `#errors` to `Array`:

```ts
#errors: Array<Diagnostic> = [];
#storeError(msg, loc) { this.#errors.push({ message: msg, line: loc.line, column: loc.column, filePath: this.#filePath }) }
```

`Reporter.sort` then uses numeric `line`/`column` directly, no `split(":")`.

- **Variables:** Keep `Map` for now but **key by `name` + `scopeId`** or store per-node `range`. Short-term, document limitation: “no shadow support”.

- **Shared ref fix:** Store per-declarator `VariableDeclaration` clone or store `declarator` node itself, not parent.

## References

- `src/syntaxTreeProcessor.js:24-27` `Map.set(location → error)`.
- `src/reporter.js:6` sort splits location string — fragile coupling.
- ESLint scope analysis `eslint-scope` vs clone's global Map.

---

*ADR-004 — Wilson: `Map` is right for O(1) variable lookup, wrong for errors where Array is purer. Explicit trade-off documented, amend before rule #3.*
