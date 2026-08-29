# ADR-005 — Traversal Strategy: Hand-Rolled DFS Recursion + Hook Map

| Field | Value |
|-------|-------|
| **Status** | **Accepted (implicit) → Revisit (technical debt)** |
| **Date** | 2024-03-30 (commit `e06e2f5` create traverser) · Reviewed 2026-08-29 |
| **Deciders** | Samuel Ricardo, Wilson |
| **Scope** | `src/syntaxTreeProcessor.js:110-123` — `#traverse(node)` + `hooks` map |

## Context

After parsing, need to visit every AST node to apply rules (`Literal` → quote, `VariableDeclaration` → register, `ExpressionStatement` → infer). ESTree AST is a tree with known child keys per node type (via `eslint-visitor-keys`). Options:

- **Hand-rolled DFS recursion** with `for..in` over all keys + `hooks` map dispatch (`hooks[node.type]?.()`).
- **Library visitor** `estraverse`, `@eslint/traverse`, `eslint-visitor-keys` + explicit `visitorKeys[ node.type ]`.
- **Iterative stack** to avoid recursion depth.

Constraint: Zero extra deps initially; want minimal LOC to demo visitor pattern.

## Decision

**Hand-rolled recursive traversal:**

```js
#traverse(nodeDeclaration) {
  let hooks = {
    Literal: (node) => this.#handleLiteral(node),
    variableDeclaration: (node) => this.#handleVariableDeclaration(node), // BUG lowercase
    ExpressionStatement: (node) => this.#handleExpressionStatement(node),
  };
  hooks[nodeDeclaration?.type]?.(nodeDeclaration);
  for (let key in nodeDeclaration) {
    if (typeof nodeDeclaration[key] !== "object") continue;
    this.#traverse(nodeDeclaration[key]);
  }
}
```

Called as `this.#traverse(ast)` in `process()` then `#checkDeclarationsThatNeverChanged()`.

## Consequences

### Positive

- **Zero dep:** No `estraverse`, no `visitor-keys` — 13 LOC.
- **Conceptually simple:** Demonstrates Visitor-like dispatch via object map.
- **Works for demo:** If bug fixed, traverses `Program → body[] → VariableDeclaration → ...` and catches literals.

### Negative

- **Critical bug B02:** Hook key `variableDeclaration` lowercase never matches ESTree `VariableDeclaration` (capital V) → `#variables` empty → entire `var`→`let`/`const` fix dead. Proves no tests.
- **Visits non-node objects:** `for..in` iterates `loc`, `range`, `raw`, `comments` etc. Each is `object` (`loc` is `{start:{line,column}, end:...}`) → recurses into them, then `hooks[undefined]?.()` safe but wasted. Also visits `Array` indices (body[0], body[1]) correctly by accident.
- **Visits arrays via `for..in` over indices:** Works but also visits `length`? No, `length` is number → skipped. But `Array` itself is object, so `for..in` visits `0,1,2` keys — okay but not explicit.
- **Stack overflow risk:** Recursive `for..in` depth = AST depth. Deep nesting (`(((...((x)))))` 10k depth) → `Maximum call stack size exceeded`, crash, no guard. Real ESLint uses iterative or limited recursion.
- **No enter/exit:** Real Visitor has `enter`/`exit` phases for scope push/pop. Clone only has pre-order `enter`, cannot handle block-scope exit.
- **Re-creates `hooks` per node:** `let hooks = {...}` inside `#traverse` → allocates object per node (O(n) allocations). Should be class field.
- **Circular risk:** If AST had circular refs (not ESTree but `parent` pointers if added), `for..in` would loop infinitely. No `visited` WeakSet.

## Trade-offs Explicit

| Dimension | Hand-rolled DFS (chosen) | estraverse / @eslint/traverse (alt) | Iterative + visitor-keys (alt) |
|-----------|--------------------------|--------------------------------------|--------------------------------|
| **Deps** | ✅ 0 | 🔴 +1 dep | 🔴 +1 dep (`eslint-visitor-keys`) |
| **Correctness** | 🔴 Visits non-nodes, bug-prone string keys | ✅ Only known child keys | ✅ Only child keys + stack safe |
| **Perf / Alloc** | 🔴 Allocs hooks per node | 🟡 Allocs visitor obj once | ✅ Stack array, no recursion |
| **Features** | 🔴 No enter/exit, no scope | ✅ Enter/exit, break/skip | ✅ Enter/exit |
| **Simplicity** | ✅ 13 LOC | 🟡 Library API to learn | 🟡 More LOC |

## Alternatives Considered

1. **`eslint-visitor-keys@3.4.3`** (already transitive via `espree`): Use `visitorKeys[node.type]` to only traverse known child keys. Rejected initially for “no dep needed”.
2. **`estraverse.traverse(ast, {enter})`:** Mature, handles arrays, skip, break. Rejected for minimalism.
3. **Iterative stack:** `stack=[ast]; while(stack.length){ node=stack.pop(); hooks[node.type]?.(node); push(children) }` — avoids recursion, easy to add depth limit.

## Recommendation (Wilson)

- **Fix P0 bug:** `variableDeclaration` → `VariableDeclaration`.
- **Fix efficiency:** Move `hooks` to class field, or better, define `visitor` object:

```ts
#visitors = {
  Literal: this.#handleLiteral.bind(this),
  VariableDeclaration: this.#handleVariableDeclaration.bind(this),
  ExpressionStatement: this.#handleExpressionStatement.bind(this),
}
#traverse(node) {
  if (!node || typeof node.type !== 'string') return;
  this.#visitors[node.type]?.(node);
  for (const key of (visitorKeys[node.type] || [])) {
    const child = node[key];
    if (Array.isArray(child)) child.forEach(c => this.#traverse(c));
    else if (child?.type) this.#traverse(child);
  }
}
```

- **Use** `eslint-visitor-keys` already installed.
- **Add** iterative alternative if large files are target.

## References

- `src/syntaxTreeProcessor.js:110-123` source.
- `eslint-visitor-keys@3.4.3` — authoritative list of child keys per node type.
- Real ESLint `lib/linter/linter.js` uses `Traverser` with `visitorKeys`.

---

*ADR-005 — Wilson: Visitor pattern is correct intuition, but hand-rolled `for..in` over all keys is simplicity over correctness — debt to repay before adding scopes.*
