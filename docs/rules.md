# 📏 Rules — eslint-clone

> **2 synthetic rules. Zero config. Pure ASTM walk.** This page is the spec — what each rule does, why, examples, and where it breaks today.

---

## Overview

| # | Id | Real ESLint Equivalent | Type | Fixable | Status Today |
|---|----|------------------------|------|---------|--------------|
| R01 | `single-quote` | `quotes: ["error","single"]` (10% of that rule) | Layout | Report only, intended fix | 🟡 Reports 7/7, **0/7 fixes** (B03) |
| R02 | `prefer-const-let` | `no-var` + `prefer-const` (heuristic) | Suggestion | `var`→`const`/`let` mutation | 🔴 **Dead 0/3** (B02 hook casing) |

Coverage: **1.2% of ESLint core (~120 rules)** — see [`discovery.md`](./discovery.md) §6.

---

## R01 — `single-quote` — Enforce Single Quotes

### Spec

- **Trigger:** `Literal` node where `typeof value === "string"` and `raw.includes('"')`
- **Message:** `"use single quotes instead of double quotes"`
- **Location:** `node.loc.start` (`line` + `column+1` 1-based)
- **Fix (intended, not yet correct):** `node.raw = "'" + value.replace(/'/g, "\\'") + "'"` → `astring` should emit `'`

```mermaid
flowchart LR
    A[Literal<br/>value: string<br/>raw: '"hi"'] --> B{raw includes '"'?}
    B -- yes --> C[storeError<br/>singleQuote]
    B -- no --> D[skip]
    C --> E[mutate raw → 'hi'<br/>B03 missing today]
```

### Examples

| Input | Output (expected) | Output (today) | Diagnostic |
|-------|-------------------|----------------|------------|
| `var a = "hi"` | `var a = 'hi'` *(or `const` after R02)* | `var a = "hi"` (unchanged) | ✅ 1 error reported, ❌ 0 fixed |
| `var a = 'hi'` | `var a = 'hi'` | `var a = 'hi'` | 0 errors (correct) |
| `` var a = `hi ${x}` `` | `` var a = `hi ${x}` `` | same | 0 (TemplateLiteral, not Literal) |
| `var a = "it's"` | `var a = 'it\'s'` | `var a = "it's"` (unchanged) | 1 error, escaping required |
| `var a = "Hello 🌍"` | `var a = 'Hello 🌍'` | `var a = "Hello 🌍"` | 1 error, unicode preserved |
| `""` | `''` | `""` | 1 error, empty string |
| `"  "` (whitespace) | `'  '` | `"  "` | 1 error |

### Edge Cases & Decisions

| Case | ESLint does | Clone does | Test ID |
|------|-------------|------------|---------|
| `"use strict"` directive at `Program.body[0]` | Exempt if `directive`? ESLint `quotes` has exception | Flags it → **false positive** (undocumented) | LIT-09 |
| Comment `// "hi"` | Ignores (non-Literal) | Ignores (correct) | LIT-10 |
| `"\"mixed\""` (`"'hi'"`) | Depends `avoidEscape` | `includes('"')` false for `'"hi"'` → no error (correct for outer `'`) but would flag `'"a"'` | LIT-05 |
| `raw` undefined (parser without `raw:true`) | N/A | Silent skip `!(raw && ...)` → no error, no throw | LIT-04 |

### Fixture Evidence

`target/error.js` line 1: `var text = "Hello World" + "! :D"` → **2 literals** `"Hello World"` at `1:12` + `"! :D"` at `1:28` → both reported, neither fixed (B03). Lines 19/21 (`","` / `"."`) same.

See `testing.md` §6 LIT-01..11 harness.

---

## R02 — `prefer-const` / `prefer-let` — `var` → `const`/`let`

### Spec (Heuristic State Machine)

> *Not scope-aware.* Uses flat `Map<name, {originalKind, stage, nodeDeclaration}>` keyed by identifier string. Stage = `declaration` → `expressionDeclaration`.

```mermaid
stateDiagram-v2
    [*] --> declaration : VariableDeclaration<br/>var x = {}<br/>store {kind, stage=declaration}
    declaration --> expressionDeclaration : MemberExpression<br/>x.name = 1<br/>heuristic: mutation, not reassign<br/>→ prefer const if still var
    declaration --> expressionDeclaration : Assignment<br/>x = 2<br/>if already let → stay<br/>else → let + report
    expressionDeclaration --> expressionDeclaration : further x = 3 (idempotent)
    declaration --> [*] : checkDeclarationsNeverChanged<br/>if still declaration & kind != const<br/>→ const + report
    expressionDeclaration --> [*]
```

| Scenario | `originalKind` | `stage` in | Expression | Result today | Expected |
|----------|----------------|------------|------------|--------------|----------|
| `var x=1` never re-assigned | `var` | `declaration` | — (after traverse → `checkNeverChanged`) | 🔴 0 (B02) | `const x=1` + 1 error |
| `var x={}; x.y=1` (member only) | `var` | `declaration` | `MemberExpression` | 🔴 0 (B02) | `const x={}` + 1 error |
| `var x=1; x=2` (reassigned) | `var` | `declaration` | `AssignmentExpression` | 🔴 0 (B02) | `let x=1` + 1 error |
| `var x={}; x.y=1; x=2` | `var` | `declaration` → `const` | `Assignment` after member | 🔴 0 | `let x` (const→let flip) + 1 error |
| `let x=1; x=2` | `let` | — | — | 0 (correct) | 0 (already let) |
| `const x={}; x.y=1` | `const` | — | — | 0 (correct) | 0 (early return) |
| `var a=1, b=2` (multi) | `var` | `declaration` | — | 🔴 0 + shared-ref bug | `const a=1, b=2` (or split) + 2 errors |

### Why It Fails Today

```js
// src/syntaxTreeProcessor.js:113 — the one-character bug
hooks = {
  Literal: ...,
  variableDeclaration: ..., // 🔴 B02: ESTree is "VariableDeclaration" capital V
  ExpressionStatement: ...,
}
// hooks["VariableDeclaration"] → undefined → #variables stays empty
// → #handleExpressionStatement early-returns !has(varName)
// → #checkDeclarationsThatNeverChanged iterates empty
```

*Prove:* `error.linted.js` still `var text`, `var neverAssigned`, `var tobeReassigned` — identical to input, yet Reporter says "Code fixed".

### Examples (expected after H0)

```js
// Input
var text = "Hello World";
var neverAssigned = {};
neverAssigned.name = "Samuel";
var tobeReassigned = {};
tobeReassigned = {name: "ana"};
let ok = 1;

// Expected linted (H0):
const text = 'Hello World';            // var→const (never changed) + single
const neverAssigned = {};              // var→const (member only)
neverAssigned.name = 'Samuel';
let tobeReassigned = {};               // var→let (reassigned)
tobeReassigned = {name: 'ana'};
let ok = 1;                            // untouched

// Diagnostics (10 total: 7 quotes + 3 var):
// 1:12  use single quotes
// 1:28  use single quotes
// 1:1   use "const" instead of "var"  (text)
// 3:1   use "const" instead of "var"  (neverAssigned)
// 6:1   use "let" instead of "var"    (tobeReassigned)
// ...
```

### Edge Cases

| Case | Code | Expected | Today | Correctness |
|------|------|----------|-------|-------------|
| Destructuring | `var {a}=o` | Graceful skip or `const {a}` | `declaration.id.name` undefined → `TypeError` or skip | Untested — may throw |
| Shadow | `var x=1; function f(){ var x=2; x=3 }` | `const x` global + `let x` inner | Map collision → last write wins (1 not 2) | Untested |
| `x++` UpdateExpression | `var x=1; x++` | `let x` | No handling `!expression.left` → return → 0 | Untested (FN-05) |
| Loop | `for(var i=0;i<10;i++)` | `let i`? | Not handled | Untested |
| `a.b.c=1` | `var o={}; o.a.b=1` | `const o` or graceful | `varName=(left.object||left).name` gives `"a"` not `"o"` → `!has` → 0 | Bug B15 |
| `var a=1, b=2; b=3` | Shared ref | `a:const, b:let` | Same `nodeDeclaration` ref → both mutated to same kind | Bug B11 |

See `testing.md` VAR-01..15 + BVA-VAR-01..11.

---

## Report & Fix Contract (Divergence Today)

| Rule | Reported | Mutated | `astring` output | Idempotent `lint(lint(code))` | Comments preserved |
|------|----------|---------|------------------|-------------------------------|--------------------|
| `single-quote` | 7/7 | 0/7 | `"` re-emitted | No (never fixed) | No (`astring` strips 4 lines) |
| `prefer-const/let` | 0/3 | 0/3 | `var` unchanged | No | No |

**H0 contract:** `diagnostics.length === fixes.length`, `lint(fixed).errors === 0`, `fixed` parses without `SyntaxError`, comments preserved.

---

## Adding a Third Rule (Guidance)

Today: edit `SyntaxTreeProcessor` private + hook map (OCP violation).  
Target (Phase 2): `Rule` interface — see [`configuration.md`](./configuration.md) §4:

```js
// rules/semi.js (proposed)
export default {
  meta: { type:"layout", fixable:"code", docs:{description:"require semicolon"} },
  create(ctx){
    return {
      ExpressionStatement(node){ if(!ctx.sourceCode.text.slice(node.range[1]-1, node.range[1]).includes(";")) ctx.report({node, message:"missing semicolon", fix(f){return f.insertTextAfter(node,";")}}) }
    }
  }
}
```

Do not add `semi` before fixing P0 + `Rule` split — see [`roadmap.md`](./roadmap.md) H2.

---

*Sources: `src/syntaxTreeProcessor.js` 147 LOC, `target/error.js` snapshot, Carla VAR/LIT tables, Tiago §4 quality.*
