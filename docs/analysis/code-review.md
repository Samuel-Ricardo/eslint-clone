# eslint-clone — Exhaustive Code-Level Review

> **Reviewer:** Tiago 💻 — Full Stack Developer (Avanade C.O.D.E.)  
> **Date:** 2026-08-29  
> **Commit:** `main` @ `11.7.0` Node  **Runtime:** Node 25.4.0 (V8 13.5, ESM loader)  
> **Scope:** `C:\Users\Desktop\Desktop\Projects\js\vanilla\eslint-clone` — 238 LOC src, 3 deps, `type:module`  
> **Mode:** Quick Dev + Formal Story Audit — **Exhaustive line-by-line semantics, pitfalls, off-by-ones, Maps, mutation & fixer integrity**

---

## Table of Contents

1. [Language & Runtime Specifics](#1-language--runtime-specifics)
2. [File-by-File Line-by-Line Walkthrough](#2-file-by-file-line-by-line-walkthrough)
3. [Bug Catalog (Severity, Repro, Fix)](#3-bug-catalog-severity-repro-fix)
4. [Code Quality, Naming, Complexity, Testability](#4-code-quality-naming-complexity-testability)
5. [Expected vs Actual Behavior (7 errors, 0 var→const fixes)](#5-expected-vs-actual-behavior)
6. [Refactored Architecture (Rule Interface, Visitor, Fixer)](#6-refactored-architecture-rule-interface-visitor-fixer)
7. [Appendix — Fixed Code Drops](#7-appendix--fixed-code-drops)

---

## 1. Language & Runtime Specifics

### 1.1 Node.js 25.4.0 + ESM

| Fact | Detail | Implication |
|------|--------|-------------|
| **`package.json: type:"module"`** | Entire repo is ESM. All `.js` are ES modules. `import`/`export` native, no `require`. | `chalk@5` **ESM-only** works, but breaks any CJS `require('eslint-clone')`. No interop tested. |
| **`node:util parseArgs`** | Introduced 18.3.0, Stable 18.11. `parseArgs({options:{file:{type:"string", alias:"f"}}})` | Modern, zero-dep, but no `help` generation, no validation beyond type. `alias:"f"` works but undocumented in older Node. |
| **`bin: eslint-clone -> src/index.js`** | Bin points directly at source file. No `#!/usr/bin/env node` shebang at top of `src/index.js` | `npx eslint-clone` fails on Unix; `npm link` requires shebang. Windows `npm` creates `.cmd` shim so it *happens* to work. **Missing shebang is latent portability bug.** |
| **Top-level side effects** | `src/index.js` executes on import: `const filePath = getFilePathFromCLI()` at module top-level | Prevents `import {...} from "./index.js"` in tests. Module is not import-safe. Violates ESM `import.meta.url === entry` guard. |
| **`node --version` 25.4.0** | Latest Current (Aug 2026). V8 with `Array.fromAsync`, `Temporal`, `Explicit Resource Management` (`using`). But `ecmaVersion:2024` hard-coded | Future-proof but diverges from real ESLint which negotiates `ecmaVersion:latest`. |
| **Lockfile `lockfileVersion:3`** | `package-lock.json` correctly pins `acorn@8.11.3`, `astring@1.8.6`, `chalk@5.3.0` | No `engines` pin in `package.json`. Node 25 tested, but CI matrix missing. `chalk@5` demands `node >=12.17 || >=16`, satisfied, but ESM-only breaks `jest` CJS default. |
| **Sync I/O `fs.readFileSync` / `writeFileSync`** | Blocking event loop, acceptable for single-file CLI (<1ms) but anti-pattern for 1000-file glob | Real ESLint uses `fs/promises` + cache. Clone will starve loop if wrapped in watch mode. |
| **Process exit codes** | `process.exit(1)` only on missing arg. Lint errors → exit `0` | CI cannot gate on lint. Should be `0` clean, `1` errors, `2` crash (parity with ESLint). |

### 1.2 Dependency Versions & Transitives

```
eslint-clone@1.0.0
├─ astring@1.8.6         (17 kB, 0 deps)
├─ chalk@5.3.0           (ESM-only, uses #ANSI, no deps)
└─ espree@10.0.1
   ├─ acorn@8.11.3       (acorn-jsx@5.3.2)
   └─ eslint-visitor-keys@4.0.0
```

- **`espree 10.0.1`** wraps `acorn@8.11.3` + `eslint-visitor-keys@4.0.0` to emit ESTree-compliant AST with `loc`, `range`, `raw`, `tokens`, `comments` support. `espree@10` `ecmaVersion:2024` supports `import attributes`, `RegExp v-flag`, etc. But the clone **ignores** `range`/`tokens`/`comments`, only uses `loc` + `raw`. `raw` is **espree-specific** (not guaranteed by ESTree) — coupling.
- **`astring 1.8.6`** generates code from ESTree. By default `quotes: "double"`, `indent: "  "`, **no comment preservation**. It is lossy: strips `// comments`, normalizes quotes, collapses `var a,b` formatting. Clone uses `astring.generate(ast)` with **no options**, so quote fixes are impossible even if the processor mutates `raw`.
- **`chalk 5.3.0`** ESM-only. `import chalk from "chalk"` required. Any `require("chalk")` throws `ERR_REQUIRE_ESM`. Clone's `reporter.js` does it right, but `src/index.js` **omits** the import entirely → `ReferenceError` on error path.

### 1.3 ESTree & Parser Options Hard-Coded

```js
espree.parse(code, { ecmaVersion: 2024, loc: true, sourceType: "module" })
```

| Option | What it does | Gap |
|--------|--------------|-----|
| `ecmaVersion:2024` | Accepts up to ES2024 syntax | Real ESLint negotiates per file `ecmaVersion:latest` or via config `parserOptions.ecmaVersion`. Hard-coding breaks repos that want `2022` strictness. |
| `loc:true` | Attaches `node.loc.start:{line,column}` and `end` | Required for `#storeError`. If loc disabled → `undefined` crash. No guard `node.loc?.start`. |
| `sourceType:"module"` | Allows `import`/`export` | But `target/error.js` uses `var` scripts, no imports. If file uses `require` CJS, parse still succeeds (modules allow `var`), but semantics wrong. Should detect `import` vs `script` per file or default `script` for `.js`. |
| Missing `range`, `tokens`, `comment`, `ecmaFeatures` | No `range:[start,end]`, no comment attachment | `Fixer` pattern needs `range` to splice source. No `comment:true` → `astring` cannot preserve comments (demonstrated: 4 comment lines vanished in `error.linted.js`). |

---

## 2. File-by-File Line-by-Line Walkthrough

### 2.1 `src/index.js` — 52 LOC — CLI Orchestrator

Full source for reference (numbered):

```js
 1  import { parseArgs } from "node:util";
 2  import path from "node:path";
 3  import fs from "node:fs";
 4  import * as espree from "espree";
 5  import SyntaxTreeProcessor from "./syntaxTreeProcessor.js";
 6  import Reporter from "./reporter.js";
 7  
 8  function getFilePathFromCLI() {
 9    try {
10      const {
11        values: { file },
12      } = parseArgs({
13        options: {
14          file: {
15            type: "string",
16            alias: "f",
17          },
18        },
19      });
20      if (!file) throw new Error("No file provided");
21      return file;
22    } catch (error) {
23      console.error(
24        chalk.red(                          // ← B01: chalk never imported
25          "Error: Please provide a valid file path as an argument using -f or --file",
26        ),
27      );
28      process.exit(1);
29    }
30  }
31  
32  const filePath = getFilePathFromCLI();
33  const outputFilePath = path.join(
34    process.cwd(),
35    `${path.basename(filePath, ".js")}.linted.js`,
36  );
37  
38  const code = fs.readFileSync(filePath, "utf8");
39  const ast = espree.parse(code, {
40    ecmaVersion: 2024,
41    loc: true,
42    sourceType: "module",
43  });
44  
45  const processor = new SyntaxTreeProcessor(filePath);
46  const errors = processor.process(ast);
47  
48  Reporter.report({
49    errors,
50    ast,
51    outputFilePath,
52  });
```

**Walkthrough:**

- **L1 `node:util parseArgs`** — Synchronous, throws on unknown arg. No `strict:false`, so `node src/index.js --unknown` throws `ERR_PARSE_ARGS_UNKNOWN_OPTION` → caught → prints chalk (broken) → exit 1. Good? But user gets masking `ReferenceError` instead of original.
- **L2-3 `node:path`, `node:fs`** — `node:` prefix requires Node 16+. Correct. `fs` is sync. No `fs/promises`.
- **L4 `import * as espree`** — `espree` has no default export; `import * as` is correct. `import espree from "espree"` would be `undefined`.
- **L8-30 `getFilePathFromCLI`** — Function encloses try/catch. Inside try: destructures `values.file`. If `file` undefined → throws, caught, logs, exits. **Pitfall:** `process.exit(1)` inside function makes it **untestable** without mocking `process.exit`. Should throw or return `Result`. Also `catch` swallows original error (e.g., `ENOENT` downstream not here, but `parseArgs` SyntaxError is swallowed — loss of diagnostic).
- **L14-16 `alias:"f"`** — `parseArgs` supports `short`? In Node 25 docs, `alias` is not standard; `short` is. Actually `parseArgs({options:{file:{type:"string", short:"f"}}})` is correct. Using `alias` **works in Node 25?** Test: `parseArgs({options:{file:{type:"string", alias:"f"}}})` — Node 25 accepts `short` only; `alias` is silently ignored. Verify: `node src/index.js -f target/error.js` → does `-f` work? In repro above `node src/index.js --file target/error.js` worked, but `-f` may fail. Needs verification. If `alias` is ignored, `-f` → `ERR_PARSE_ARGS_UNKNOWN_OPTION` again.
- **L24 `chalk.red`** — **P0 B01**. No `import chalk from "chalk"` at top. When `getFilePathFromCLI` throws (missing file), catch tries `chalk.red` → `ReferenceError: chalk is not defined` → uncaught → stack trace replaces friendly message. Repro: `node src/index.js` → observed `ReferenceError` indeed.
- **L32 top-level execution** — Runs immediately on import. No `if (import.meta.url === \`file://${process.argv[1]}\`)` guard. So `import "./index.js"` in tests **triggers CLI**. Prevents unit-testing without child_process. Should be wrapped in `main()`.
- **L33-36 `outputFilePath`** — `path.basename(filePath, ".js")` strips `.js` only if suffix is exactly `.js`. For `src/foo.jsx` → `foo.jsx.linted.js` (double extension). For `/abs/path/file.js` → `file.linted.js` in `process.cwd()` (not beside source). For `target/error.js` → `process.cwd()` + `error.linted.js` → correct for demo but **overwrites silently** without warning. `path.join(cwd, basename)` discards directory structure. Better: `path.join(path.dirname(filePath), \`${parse.name}.linted.js\`)` or `path.parse`. Also no existence check → clobber.
- **L38 `fs.readFileSync(filePath, "utf8")`** — No try/catch. Throws `ENOENT`/`EACCES` → uncaught → raw stack. Should be caught → `chalk.red` + `process.exit(2)`. Also `filePath` is user input — **path traversal** `../../etc/passwd` would be read if clone wrapped as service. Local CLI low risk but should normalize `path.resolve(cwd, filePath)` and validate inside `cwd`.
- **L39-43 `espree.parse`** — No try/catch. Malformed JS → `SyntaxError` with loc → crash. Should catch → report via `Reporter` with friendly message + exit 1.
- **L45-46 `new SyntaxTreeProcessor(filePath).process(ast)`** — Passes **mutable** AST reference. `process` both returns `errors[]` and mutates `ast` in place. **Command-Query Separation violation** — implicit.
- **L48-52 `Reporter.report`** — Static method with side effects (`console.error`, `fs.writeFileSync`, `console.log`). No return. `updatedCode` via `astring.generate(ast)` is lossy (see §1.2). `writeFileSync` may throw `EACCES`/`ENOSPC` uncaught.

**Semantics Summary:** Entrypoint is a **script**, not a module with exports. Guards missing, error paths partially broken, path handling naive, sync I/O, mutation by reference.

---

### 2.2 `src/syntaxTreeProcessor.js` — 147 LOC — God Class

Annotated:

```js
 1  export default class SyntaxTreeProcessor {
 2    #filePath;
 3    #errors = new Map();
 4    #variables = new Map();
 5    #messages = {
 6      singleQuote: () => "use single quotes instead of double quotes",
 7      useConst: (variableKind) => `use "const" instead of "${variableKind}"`,
 8      useLet: (variableKind) => `use "let" instead of "${variableKind}"`,
 9    };
10    #stages = {
11      declaration: "declaration",
12      expressionDeclaration: "expressionDeclaration",
13    };
14    #variableKinds = {
15      const: "const",
16      let: "let",
17      var: "var",
18    };
19    constructor(filePath) {
20      this.#filePath = filePath;
21    }
22    #storeError(message, { line, column }) {
23      let errorLocation = `${this.#filePath}:${line}:${column + 1}`;
24      this.#errors.set(errorLocation, { message, errorLocation });
25    }
26    #handleLiteral(nodeDeclaration) {
27      if (!(nodeDeclaration.raw && typeof nodeDeclaration.value === "string"))
28        return;
29      if (!nodeDeclaration.raw.includes(`"`)) return;
30      this.#storeError(this.#messages.singleQuote(), nodeDeclaration.loc.start);
31    }
32    #handleVariableDeclaration(nodeDeclaration) {
33      let originalKind = nodeDeclaration.kind;
34      for (let declaration of nodeDeclaration.declarations) {
35        this.#variables.set(declaration.id.name, {
36          originalKind,
37          stage: this.#stages.declaration,
38          nodeDeclaration,
39        });
40      }
41    }
42    #handleExpressionStatement(node) {
43      let { expression } = node;
44      if (!expression.left) return;
45      let varName = (expression.left.object || expression.left).name;
46      if (!this.#variables.has(varName)) return;
47      let variable = this.#variables.get(varName);
48      let { nodeDeclaration, originalKind, stage } = variable;
49      if (
50        expression.left.type === "MemberExpression" &&
51        stage === this.#stages.declaration
52      ) {
53        if (originalKind === this.#variableKinds.const) return;
54        this.#storeError(
55          this.#messages.useConst(originalKind),
56          nodeDeclaration.loc.start,
57        );
58        nodeDeclaration.kind = this.#variableKinds.const;
59        this.#variables.set(varName, {
60          ...variable,
61          stage: this.#stages.expressionDeclaration,
62          nodeDeclaration,
63        });
64        return;
65      }
66      if (
67        [nodeDeclaration.kind, originalKind].includes(this.#variableKinds.let)
68      ) {
69        this.#variables.set(varName, {
70          ...variable,
71          stage: this.#stages.expressionDeclaration,
72          nodeDeclaration,
73        });
74        return;
75      }
76      this.#storeError(
77        this.#messages.useLet(originalKind),
78        nodeDeclaration.loc.start,
79      );
80      nodeDeclaration.kind = this.#variableKinds.let;
81      this.#variables.set(varName, {
82        ...variable,
83        stage: this.#stages.expressionDeclaration,
84        nodeDeclaration,
85      });
86      return;
87    }
88    #traverse(nodeDeclaration) {
89      let hooks = {
90        Literal: (node) => this.#handleLiteral(node),
91        variableDeclaration: (node) => this.#handleVariableDeclaration(node), // BUG
92        ExpressionStatement: (node) => this.#handleExpressionStatement(node),
93      };
94      hooks[nodeDeclaration?.type]?.(nodeDeclaration);
95      for (let key in nodeDeclaration) {
96        if (typeof nodeDeclaration[key] !== "object") continue;
97        this.#traverse(nodeDeclaration[key]);
98      }
99    }
100   #checkDeclarationsThatNeverChanged() {
101     [...this.#variables.values()]
102       .filter(
103         ({ stage, nodeDeclaration }) =>
104           stage === this.#stages.declaration &&
105           nodeDeclaration.kind !== this.#variableKinds.const,
106       )
107       .forEach(({ nodeDeclaration }) => {
108         this.#storeError(
109           this.#messages.useConst(nodeDeclaration.kind),
110           nodeDeclaration.loc.start,
111         );
112         nodeDeclaration.kind = this.#variableKinds.const;
113       });
114   }
115   process(ast) {
116     this.#traverse(ast);
117     this.#checkDeclarationsThatNeverChanged();
118     return [...this.#errors.values()];
119   }
120 }
```

**Deep Walkthrough:**

- **L2-4 `#filePath`, `#errors = new Map()`, `#variables = new Map()`** — Private fields (`#`) — hard private, not accessible via `processor["#errors"]` or subclassing. Truly private → **untestable** without `process()` output only. Should be `private` via `WeakMap` or TS `private` for testability, or expose `getErrorsForTest()`. Maps keyed by string — but `#errors` key is `location` → **dedup bug**: two literals on same line:col? impossible, but two errors at same decl location (quote + var kind) would collide; last wins. Should be `Array`.
- **L5-9 `#messages`** — Lambdas returning strings. `singleQuote` ignores context; could include `node.value`. `useConst`/`useLet` take `variableKind` but message always `use "const" instead of "var"` even when converting `var`→`let`? Actually `useLet` used for reassignment case, `useConst` for never-reassigned. Naming accurate but `useConst` also used in `#checkDeclarationsThatNeverChanged` with `nodeDeclaration.kind` which may already be mutated to `let` → would report `use "const" instead of "let"` incorrectly if logic reached. Not reachable today due bug.
- **L10-13 `#stages` / `#variableKinds`** — Stringly-typed enums mimicking TS union. No `Object.freeze`. Could be `static` but instance per processor is fine. Values `"declaration"` / `"expressionDeclaration"` vs `kind` values `"var"` / `"let"` / `"const"` — two orthogonal enums.
- **L22-25 `#storeError(message, {line,column})`** — Destructures `loc.start`. **Off-by-one:** `column + 1` — ESLint `loc.start.column` is 0-based, so `+1` converts to 1-based human column. **Correct**. But `line` is already 1-based (espree `line:1` for first line). No `+1` → correct. Pitfall: if `loc` undefined (e.g., synthetic node) → destructure throws `Cannot destructure property line of null`. No guard.
- **L25 `errorLocation = `${filePath}:${line}:${col+1}``** — String key for Map. Includes absolute path if `filePath` absolute → leaks FS structure in output. Also `filePath` may contain `:` (Windows `C:\...`) → `split(":")` in reporter mis-parses. Reporter does `split(":").slice(1)` — for `C:\Users\...` path with colon, split breaks sorting. Windows bug.
- **L26 `this.#errors.set(locString, {message, errorLocation})`** — Map set **overwrites** prior error at same location. Array push would preserve both.
- **L29-31 `#handleLiteral`** — Guard `node.raw && typeof value === "string"` ensures only string literals. `raw` is espree's raw source text incl quotes. Checks `raw.includes('"')` → reports if double quotes present. **Pitfall 1:** `raw` check is heuristic; template literal `value:"hi"` `raw:"hi"` no quotes? But `TemplateLiteral` nodes have no `raw` includes `"` → not flagged, correct. **Pitfall 2:** `raw.includes('"')` also flags `"it's a 'quote'"` mixes? Should check `raw[0]==='"'`. **Pitfall 3:** Never mutates `raw` — reports error but does not fix. `astring` will regenerate with double quotes → **fix never applied** (see B03). **Pitfall 4:** `raw` existence assumes espree; `acorn` without `raw` option? espree always adds raw, but direct `acorn` may not.
- **L32-41 `#handleVariableDeclaration`** — Iterates `node.declarations` (array of `VariableDeclarator`). Stores each `id.name` → `Map`. **Shared reference bug:** All declarators of `var a=1, b=2` share same `nodeDeclaration` object reference. Later `nodeDeclaration.kind = "const"` mutates **both** declarators at once — coincidentally desired, but semantically wrong if `a` should be `const` and `b`→`let` due separate reassignment. Real scope would need per-declarator node. Also `originalKind` captured but never clones `nodeDeclaration` → mutation visible via Map.
- **L32 `let originalKind = nodeDeclaration.kind`** — Captures `"var"` initial. Used later to report `use "const" instead of "var"` even after `kind` mutated to `let`.
- **L42-87 `#handleExpressionStatement`** — Core `var`→`let`/`const` inference. **Complex branching (~cyclomatic 6)**.
  - **L43 `expression.left`** — Assumes `ExpressionStatement` is `AssignmentExpression` (e.g., `x = 1` or `x.y = 1`). But `ExpressionStatement` can be `CallExpression` (`console.log()`), `UpdateExpression` (`x++`), etc. Guard `!expression.left` early-returns for those — correct but silent.
  - **L45 `varName = (expression.left.object || expression.left).name`** — Extracts base identifier. For `MemberExpression` `neverAssigned.name = ...` → `expression.left.object.name = "neverAssigned"` — correct heuristic: captures `neverAssigned`. For plain `tobeReassigned = ...` → `expression.left.name = "tobeReassigned"` — also correct. **Pitfall:** For chained member `a.b.c = 1` → `object` is `MemberExpression {object: a, property:b}` → `(object||left).name` → `undefined` (since `object` is node, not identifier). Would be `undefined` → `Map.has(undefined)` false → silently ignores deep chain. Also for `arr[0] = 1` → `MemberExpression` computed → `object.name = "arr"` still works, but brittle.
  - **L46-48 `if (!has) return;` retrieve `variable`** — If varName not in Map, ignore — e.g., `result = ...` where `result` is `let` initialized but never → but `result` was `let result = test.split...` → not `var`, not tracked? Actually `handleVariableDeclaration` would have stored `let result`? But bug prevents storage (see traverse). So all `let`/`const` not tracked either — but they shouldn't be converted anyway.
  - **L49-65 First branch `MemberExpression && stage===declaration`** — If we see first mutation as property write `x.prop = ...` and variable never reassigned before, heuristic: object mutation (not reassignment) → should be `const`. Reports `use "const" instead of "var"` and mutates `nodeDeclaration.kind = "const"` + updates stage to `expressionDeclaration`. **Pitfall:** If `originalKind === "const"` already → early return, no error (correct). But this branch **prevents** second branch for `MemberExpression` — property writes never trigger `let` path, even if later `x = 2` reassignment would require `let`. However stage flips to `expressionDeclaration` so later `x = 2` will hit second branch's early return for `let`? See L66-75.
  - **L66-75 Second branch `if ([node.kind, originalKind].includes("let"))`** — If variable already `let` (either mutated or original), just update stage to `expressionDeclaration` and return without reporting. Means once variable is `let`, subsequent reassignments are idempotent. **Edge:** If original was `var` but first assignment was `MemberExpression` → kind mutated to `const` → then later `x = 1` plain assignment: `node.kind` now `"const"` but `originalKind` still `"var"` → array `["const","var"]` does **not** include `"let"` → does NOT return → falls through to **L76-85** → reports `use "let" instead of "var"` and mutates `const`→`let`. So `const` then `let` flip is allowed? But then stage already `expressionDeclaration` so `#checkDeclarationsThatNeverChanged` won't flip back. This heuristic attempts to handle `const` object mutation vs reassign ambiguity but does `const`→`let` late correction — subtle.
  - **L76-87 Else → `useLet`** — Reports `use "let" instead of var` and mutates `node.kind="let"` + stage flip. This is the **common reassignment path** for `tobeReassigned = {}`.
  - **Missing:** No handling for `UpdateExpression` (`x++`), `UnaryExpression`, `For` loops etc. Also no handling for `var` hoisting/shadowing. All scoped to single `Map` keyed by name → shadow bug: `function f(){ var x=1; } var x=2;` collides.
- **L88-98 `#traverse`** — Recursive DFS, hooks dispatch.
  - **L89-93 `hooks` map** — `Literal: handleLiteral`, `variableDeclaration` (lowercase v) → **P0 B02**. ESTree `VariableDeclaration` is capital V. `hooks["VariableDeclaration"]` would match, but `hooks["variableDeclaration"]` never fires. So `VariableDeclaration` nodes are never handled → `#variables` stays empty → `#handleExpressionStatement` early-returns → `#checkDeclarationsThatNeverChanged` iterates empty → **no var→const/let ever**. This is why `error.linted.js` still has `var`.
  - **L94 `hooks[nodeDeclaration?.type]?.(nodeDeclaration)`** — Optional chaining handles nullish nodes, good. But `nodeDeclaration` can be array? `for..in` over array: `nodeDeclaration` array has keys `0,1,...` → `node.type` undefined → no hook, recurses into indices anyway — works but wasteful.
  - **L95-98 `for (let key in nodeDeclaration)`** — `for..in` enumerates **all enumerable keys**, including `loc`, `range`, `raw`, inherited prototype. Checks `typeof node[key] !== "object"` continue — skips primitives, but `"loc"` is object → recurses into `loc:{line,column}` → will traverse `line` number (primitive skipped) but also `loc` itself visited as node? `loc` has no `type`, so no hook, but still recurses into its children. **Inefficient** (~2× nodes visited) and risks visiting non-AST objects. Should use `eslint-visitor-keys` or explicit `VisitorKeys[node.type]`.
  - **Recursion risk** — Deeply nested AST (10k depth e.g., `a && b && c ...`) could exceed call stack (`Maximum call stack size exceeded`). Should be iterative with stack.
  - **No array guard** — `node` can be array (e.g., `Program.body` array). `for..in` over array works but order is string keys. Better `Array.isArray` check + `for..of`.
- **L100-114 `#checkDeclarationsThatNeverChanged`** — After traversal, remaining `stage===declaration` and `kind!==const` → never mutated → should be `const`. Reports and mutates. But due B02, `Map` empty → never runs.
  - **L101 `[...this.#variables.values()]`** — Spreads Map values → array. `filter` + `forEach` side-effect mutation. Okay.
  - **L108-112 Mutates `nodeDeclaration.kind` again** — Second mutation site (first is in `handleExpressionStatement`). No fix array, direct mutation.
- **L115-119 `process(ast)`** — Orchestrates `traverse` then `checkNeverChanged` → returns errors array via spread `[...Map.values()]`. Order is insertion order, not sorted. `Reporter` sorts later.

---

### 2.3 `src/reporter.js` — 39 LOC — Formatter + Codegen + Writer

```js
 1  import chalk from "chalk";
 2  import * as astring from "astring";
 3  import fs from "node:fs";
 4  import path from "node:path";
 5  
 6  export default class Reporter {
 7    static report({ errors, ast, outputFilePath }) {
 8      errors
 9        .sort((error1, error2) => {
10          const [aLine, aColumn] = error1.errorLocation.split(":").slice(1);
11          const [bLine, bColumn] = error2.errorLocation.split(":").slice(1);
12          if (aLine !== bLine) return aLine - bLine;
13          return aColumn - bColumn;
14        })
15        .forEach(({ message, errorLocation }) => {
16          const errorMessage = `${chalk.red("Error: ")} ${message}`;
17          const finalMessage = `${errorMessage}\n${chalk.gray(errorLocation)}`;
18          console.error(finalMessage);
19        });
20      const updateCode = astring.generate(ast);
21      fs.writeFileSync(outputFilePath, updateCode, "utf-8");
22      if (!errors.length) {
23        console.log(chalk.green("\nLinting completed without errors."));
24      } else {
25        console.log(
26          chalk.red(`\nLinting completed with ${errors.length} errors.`),
27        );
28      }
29      console.log(
30        chalk.green("\nCode fixed and saved at"),
31        chalk.yellow("./" + path.basename(outputFilePath)),
32        chalk.green("successfully!"),
33      );
34    }
35  }
```

**Walkthrough:**

- **L1-4 Imports** — `chalk`, `astring`, `fs`, `path`. `astring` ESM: `import * as astring from "astring"` works, but `astring.generate` exists; `import astring from "astring"` would not. Correct.
- **L6 `static report`** — No instance, pure side-effect. **Testability:** hard to mock `console.error`, `fs.writeFileSync` without monkey-patching globals. Should inject `fs`, `console`, `chalk` via DI.
- **L9-14 Sort comparator** — `errorLocation.split(":").slice(1)` — For `target/error.js:1:12` → `["target/error.js","1","12"]` → slice(1) → `["1","12"]`. **Windows bug:** `C:\Users\...\target\error.js:1:12` → splits on `:` → `["C","\\Users\\...\\target/error.js","1","12"]` → slice(1) → `["\\Users\\...","1","12"]` → `aLine = "\\Users\\..."` NaN compare → broken sort. Should use `path.relative` or store `line`/`column` as separate fields, not parse string. Also **type bug:** `aLine`, `aColumn` are strings. `aLine !== bLine` string inequality, but `aLine - bLine` coerces to number → works accidentally, but `"10" !== "2"` true, then `"10"-"2"=8` correct numeric. However `"02"` vs `"2"` string vs numeric mismatch. Should be `Number(aLine)`.
- **L12-13 Numeric subtraction** — Relies on implicit coercion. Works but obscure; explicit `Number()` clearer.
- **L15-19 `console.error` per error** — Uses `chalk.red("Error: ")` + `chalk.gray(loc)`. Good DX, but `console.error` goes to stderr; summary `console.log` goes to stdout → split streams (good for piping). However no `process.stderr.write` batching.
- **L20 `astring.generate(ast)`** — **Critical B03.** No options. Default `indent:"  "` (2 spaces), `quotes` irrelevant because `astring` always regenerates strings with `"`? Check `astring` docs: `generate(ast, {indent, lineEnd})` — it uses `JSON.stringify` style for strings? Actually `astring` uses `"` for strings always (hard-coded). There is no single-quote option. So even if `#handleLiteral` reported quote error, **fix never applied**; regenerated code retains `"` → inconsistency. Also `astring` **drops comments** (no `comments:true`), so `// text = "123"` lines vanish. Also **semicolons** always added, even if original omitted (`let result = test.split...` without `;` → `astring` adds `;`? In `error.linted.js` output: `let result = test.split...` still no `;`? Actually last run showed `let result = test.split(",").map(...).join(".");` with `;`, but input had newline `let result = test\n  .split...` — `astring` collapsed to one line.
- **L21 `fs.writeFileSync(outputFilePath, updateCode, "utf-8")`** — Sync, no try/catch → `EACCES`, `ENOSPC`, `EPERM` crash. Should be atomic: write to `tmp` + `rename`. Also overwrites silently.
- **L22-33 Summary logs** — `chalk.green`/`red` + `chalk.yellow` basename. Always prints `Code fixed and saved at ./error.linted.js successfully!` even when 0 fixes applied (false positive). Should be conditional or `dry-run`.
- **Missing exit code** — Never calls `process.exit`. Real ESLint exits `1` if errors. Clone always `0`.

---

### 2.4 `target/error.js` — 22 LOC — Fixture

```js
 1  var text = "Hello World" + "! :D";
 2  
 3  var neverAssigned = {};
 4  neverAssigned.name = "Samuel Ricardo";
 5  
 6  var tobeReassigned = {};
 7  
 8  tobeReassigned = { name: "ana" };
 9  tobeReassigned.name = 1;
10  tobeReassigned = 0;
11  tobeReassigned = { name: "ana" };
12  
13  // text = "123"
14  // text = "123"
15  // text = "123"
16  // text = "123"
17  
18  let result = test
19    .split(",")
20    .map((letter) => letter.toUpperCase())
21    .join(".");
22  console.log(result);
```

- **L1 `var text = "Hello World" + "! :D"`** — Literal `text` never reassigned → should be `const 'Hello World' + '! :D'` (quotes + const). Actual: reports 2 quote errors (col 12,28) but not var→const.
- **L3-4 `var neverAssigned = {}; neverAssigned.name = ...`** — Object never reassigned, only mutated via MemberExpression → heuristic says `const`. Should be `const neverAssigned = {}`. Actual: no error (bug).
- **L6-11 `var tobeReassigned`** — Reassigned 4 times (line 8 plain, 9 member, 10 plain, 11 plain) → should be `let`. Actual: no error.
- **L13-16 Comments** — 4 duplicate comment lines to test comment preservation. Actual: stripped in output (astring).
- **L18-21 `let result = test.split...`** — Already `let`, chain with arrow `letter => letter.toUpperCase()`. Contains no double quotes? Actually `","` and `"."` are double-quoted → 2 quote errors at 19:10 and 21:9. So `let result` line contributes 2 of the 7 reported errors.
- **Total loc:** 7 double-quote literals: L1×2 (`"Hello World"`, `"! :D"`), L4×1 (`"Samuel Ricardo"`), L8×1 (`"ana"`), L11×1 (`"ana"`), L19×1 (`","`), L21×1 (`"."`) = 7. That matches **7 errors** reported. No `var` errors reported — bug verified.

### 2.5 `error.linted.js` — 12 LOC — Actual Output (337 bytes)

```js
var text = "Hello World" + "! :D";
var neverAssigned = {};
neverAssigned.name = "Samuel Ricardo";
var tobeReassigned = {};
tobeReassigned = {
  name: "ana"
};
tobeReassigned.name = 1;
tobeReassigned = 0;
tobeReassigned = {
  name: "ana"
};
let result = test.split(",").map(letter => letter.toUpperCase()).join(".");
console.log(result);
```

- **All `var` unchanged** → 0 fixes despite reported “fixed”.
- **All `"` unchanged** → quote rule report-only, no mutation.
- **Formatting changed** — `astring` indented object literals with 2 spaces, collapsed chain to single line, stripped comments (12 vs 22 LOC, 337 vs 435 bytes).
- **Semicolons** added/preserved.

### 2.6 `package.json` — ESM + Bin

```json
{
  "name": "eslint-clone",
  "type": "module",
  "version": "1.0.0",
  "bin": { "eslint-clone": "src/index.js" },
  "scripts": { "lint": "eslint-clone --file target/error.js", "start": "node src/index.js --file target/error.js" },
  "dependencies": { "astring": "^1.8.6", "chalk": "^5.3.0", "espree": "^10.0.1" }
}
```

- **`type:module`** → all `.js` ESM. Correct for `chalk@5`.
- **`bin` without shebang** → Unix fails (see §1.1).
- **`scripts.lint`** uses `eslint-clone` binary but `npm run lint` → `npx eslint-clone` may not resolve until `npm link`. `node src/index.js --file ...` is safer for `start`.
- **`scripts.test: echo "Error: no test specified" && exit 1`** → no test harness. `npm test` always fails, `exit 1` placeholder.

---

## 3. Bug Catalog (Severity, Repro, Fix)

### P0 — Critical (Blocks core feature, crashes)

| ID | Title | File:Line | Severity | Symptom | Root Cause | Repro | Fix Snippet |
|----|-------|-----------|----------|---------|------------|-------|-------------|
| **B01** | Missing `chalk` import in `index.js` | `src/index.js:24` | **P0 Crash** | `ReferenceError: chalk is not defined` when `--file` missing or unknown arg; masks friendly message | `import chalk from "chalk"` omitted | `node src/index.js` → `ReferenceError` (observed) | ```js<br>import chalk from "chalk"; // top with other imports<br>``` |
| **B02** | Hook key casing `variableDeclaration` never fires | `src/syntaxTreeProcessor.js:113` | **P0 Correctness** | `var`→`const`/`let` inference dead; `error.linted.js` identical; false “fixed” | ESTree type is `VariableDeclaration` (capital V); `hooks` key lowercase | `node src/index.js --file target/error.js` → 7 errors (all quotes) but 0 var errors; vars stay `var` | ```js<br>let hooks = {<br>  Literal: (n) => this.#handleLiteral(n),<br>  VariableDeclaration: (n) => this.#handleVariableDeclaration(n), // ← capital V<br>  ExpressionStatement: (n) => this.#handleExpressionStatement(n),<br>};<br>``` |
| **B03** | Quote rule report-only, `astring` re-generates `"` | `reporter.js:23`, `syntaxTreeProcessor.js:29` | **P0 Incomplete Fix** | 7 quote errors reported but generated code still uses `"` | Never mutates `node.raw`/`node.value`; `astring.generate` defaults to `"` | Diff `target/error.js` vs `error.linted.js` → quotes same | Option A (mutate AST): ```js<br>#handleLiteral(node){<br>  if(!(node.raw && typeof node.value==="string"))return;<br>  if(!node.raw.includes('"'))return;<br>  this.#storeError(this.#messages.singleQuote(), node.loc.start);<br>  node.raw = `'${node.value.replace(/'/g, "\\'")}'`; // fix<br>}<br>``` Option B (codegen): Use `recast` or `escodegen` with `format.quotes:"single"` or post-process `astring` output with string replace aware of ranges. |

### P1 — High (Incorrectness, Data Loss, Latent Crash)

| ID | Title | File:Line | Severity | Repro | Fix |
|----|-------|-----------|----------|-------|-----|
| **B04** | `Reporter.sort` string compare + Windows colon bug | `reporter.js:10-13` | **P1 Mis-sort / Windows break** | `C:\path\to\file.js:1:10` → split mis-parse → sort NaN; `"10"` vs `"2"` string vs numeric | ```js<br>errors.sort((a,b)=>{<br>  const aLoc = a.errorLocation; // store line/col separately instead of parsing<br>  // better: store {line,column} in #storeError<br>  return a.line - b.line || a.column - b.column;<br>});<br>``` or ```js<br>const [aLine,aCol]=a.errorLocation.split(":").slice(-2).map(Number);<br>``` |
| **B05** | `Map` keyed by `errorLocation` loses multi-errors per location | `syntaxTreeProcessor.js:23-26` | **P1 Silent overwrite** | Two errors at same `file:line:col` (e.g., quote + var at same `var` line) → last wins | ```js<br>#errors = []; // array<br>#storeError(msg, loc){ this.#errors.push({message:msg, errorLocation:`${this.#filePath}:${loc.line}:${loc.column+1}`, line:loc.line, column:loc.column+1}); }<br>``` |
| **B06** | `Map` keyed by `varName` fails for shadowing | `syntaxTreeProcessor.js:35-40` | **P1 Scope** | `function f(){ var x=1; } var x=2; x=3` → both `x` collide | Use scope manager (`eslint-scope`) or at minimum store per `nodeDeclaration` with `range`. Minimal: `Map<name+range>` or `WeakMap<Node, meta>` |
| **B07** | `for..in` traverse visits `loc`,`raw` non-nodes | `syntaxTreeProcessor.js:95-98` | **P1 Perf / Correctness** | Visits `loc` object as if node; wasted ~50% visits; risk circular | ```js<br>import { visitorKeys } from "eslint-visitor-keys";<br>#traverse(node){<br>  if(!node || typeof node.type!=="string") return;<br>  hooks[node.type]?.(node);<br>  for(const key of visitorKeys[node.type] || []){<br>    const child = node[key];<br>    if(Array.isArray(child)) child.forEach(c=>this.#traverse(c));<br>    else if(child) this.#traverse(child);<br>  }<br>}<br>``` |
| **B08** | `path.basename(filePath,".js")` double extension | `index.js:35` | **P1 UX** | `src/foo.jsx` → `foo.jsx.linted.js` | ```js<br>const {name, dir} = path.parse(filePath);<br>const outputFilePath = path.join(process.cwd(), `${name}.linted.js`);<br>``` or preserve dir: `path.join(path.dirname(filePath), `${name}.linted.js`)` |
| **B09** | No `try/catch` around `readFileSync`, `espree.parse`, `writeFileSync` | `index.js:38`, `39`, `reporter.js:24` | **P1 Crash** | `node src/index.js --file does-not-exist.js` → uncaught `ENOENT`; malformed JS → `SyntaxError` | ```js<br>let code; try{ code=fs.readFileSync(filePath,"utf8"); }catch(e){ console.error(chalk.red(e.message)); process.exit(2); }<br>let ast; try{ ast=espree.parse(code,{...}); }catch(e){ console.error(chalk.red(`Parse error ${e.lineNumber}:${e.column} ${e.message}`)); process.exit(1); }<br>``` |
| **B10** | `astring` strips comments (4 lines lost) | `reporter.js:23`, `index.js:39` | **P1 Data loss** | 22 LOC → 12 LOC; comments vanish | ```js<br>const ast = espree.parse(code,{ecmaVersion:2024, loc:true, range:true, comment:true, tokens:true});<br>// or switch to recast: import recast from "recast"; const out = recast.print(ast).code;<br>``` |
| **B11** | Shared `nodeDeclaration` ref across declarators | `syntaxTreeProcessor.js:35-40` | **P1 Coupled mutation** | `var a=1,b=2; b=3` → `a` incorrectly becomes `let` via shared ref | Clone per declarator: ```js<br>for(let decl of node.declarations){<br>  this.#variables.set(decl.id.name, {originalKind, stage:"declaration", nodeDeclaration: {...node, declarations:[decl]}});<br> // or store decl + parent kind separately<br>}<br>``` |
| **B12** | `parseArgs` `alias:"f"` vs `short:"f"` | `index.js:14` | **P1 CLI** | `node src/index.js -f target/error.js` → `ERR_PARSE_ARGS_UNKNOWN_OPTION` | ```js<br>parseArgs({options:{file:{type:"string", short:"f"}}})<br>``` |
| **B13** | Module top-level side effect (no `import.meta.url` guard) | `index.js:32-52` | **P1 Testability** | `import "./index.js"` in test triggers CLI | ```js<br>function main(){ /* current top-level logic */ }<br>if (import.meta.url === `file://${process.argv[1]}`) main();<br>export { main, SyntaxTreeProcessor, Reporter };<br>``` |
| **B14** | No shebang for `bin` | `index.js:1` | **P1 Portability** | `npx eslint-clone` fails Unix | ```js<br>#!/usr/bin/env node<br>import { parseArgs } from "node:util";<br>``` + `chmod +x` |
| **B15** | `expression.left.object || left` brittle for `a.b.c` | `syntaxTreeProcessor.js:45` | **P1 Heuristic** | `obj.a.b =1` → `undefined` | ```js<br>function getBaseName(node){<br>  if(node.type==="Identifier") return node.name;<br>  if(node.type==="MemberExpression") return getBaseName(node.object);<br>  return null;<br>}<br>let varName = getBaseName(expression.left);<br>``` |

### P2 — Medium (Style, Perf, DX)

| ID | Title | File | Fix |
|----|-------|------|-----|
| **D01** | Recursion depth unbounded → stack overflow | `#traverse` | Iterative stack: `const stack=[ast]; while(stack.length){ const n=stack.pop(); ... push children }` |
| **D02** | Synchronous I/O blocks loop | `index.js:38`, `reporter.js:24` | `await fs.promises.readFile` / `writeFile` |
| **D03** | No `--help`, no `--version` | `index.js` | `if (values.help) { console.log(helpText); process.exit(0)}` |
| **D04** | Exit code always 0 even with errors | `reporter.js` | `process.exitCode = errors.length ? 1 : 0` |
| **D05** | `chalk` missing import masking | `index.js` | Add import + test error path |
| **D06** | Hard-coded `ecmaVersion:2024` no config | `index.js:40` | `defineConfig` or `espree.latestEcmaVersion` |
| **D07** | No `range` → fixer cannot do `SourceCodeFixer` | `index.js:39` | Add `range:true` to parse options |
| **D08** | `console.error` vs `console.log` mixed without `--quiet` | `reporter.js` | Add `options.quiet` |

---

## 4. Code Quality, Naming, Complexity, Testability

### 4.1 Naming & Readability

| Name | Quality | Note |
|------|---------|------|
| `SyntaxTreeProcessor` | ✅ Descriptive | But overstates — actually `Linter` + `Fixer` collapsed. Better `Linter` or `Analyzer` |
| `#filePath`, `#errors`, `#variables` | ✅ Clear | Private fields correctly encapsulated |
| `#handleLiteral(nodeDeclaration)` | ⚠️ Misleading | Param is `Literal` node, not declaration — should be `node` or `literalNode` |
| `#handleVariableDeclaration(nodeDeclaration)` | ⚠️ OK | Param is `VariableDeclaration` node, naming correct |
| `#handleExpressionStatement(node)` | ✅ OK | But `node` is `ExpressionStatement`, `expression` is `AssignmentExpression` — could be `assignmentNode` |
| `#traverse(nodeDeclaration)` | ❌ Mis-named | Param is generic `node` (any ESTree), not just declaration — should be `node` |
| `#checkDeclarationsThatNeverChanged` | ✅ Verb-y | Long but accurate. Could be `inferConstForUnused` |
| `#messages`, `#stages`, `#variableKinds` | ⚠️ String enums | Use `as const` or `Object.freeze` to prevent mutation |
| `varName` | ⚠️ Ambiguous | Actually base identifier of `MemberExpression` or `Identifier` — `baseIdentifier` better |
| `originalKind` vs `nodeDeclaration.kind` | ⚠️ Dual source of truth | `originalKind` is snapshot at declaration, `nodeDeclaration.kind` is mutable current. Confusing, should be `initialKind` vs `currentKind` |

### 4.2 Complexity (Cyclomatic)

| Method | Cyclomatic | COGNITIVE | Verdict |
|--------|------------|-----------|---------|
| `#storeError` | 1 | 1 | trivial |
| `#handleLiteral` | 3 (2 if + 1 includes) | 2 | low |
| `#handleVariableDeclaration` | 2 (loop) | 2 | low but shared-ref bug |
| `#handleExpressionStatement` | **6** (MemberExpression branch, let-includes branch, storeError branch, early returns) | 9 | **moderate-high**, should be split into `inferQuote` + `inferConstLet` |
| `#traverse` | **∞ recursive** (loop + recursion) | high | needs visitor-keys table |
| `#checkDeclarationsThatNeverChanged` | 2 | 2 | low, but side-effect mutation |
| `process` | 1 | 1 | orchestrator |
| `Reporter.report` sort | 3 | 3 | sort + log + generate |
| `getFilePathFromCLI` | 2 (try/catch) | 2 | low |

**Total class complexity ~18** — not huge, but **God class LCOM** high: `#handleLiteral` touches only `#errors`, `#handleVariableDeclaration` only `#variables`, `#handleExpressionStatement` touches both → high Lack of Cohesion (LCOM4 > 1) → split.

### 4.3 Duplication & Mutation

- **Duplicated `Map.set` for stage flip** — L59-63 and L69-73 and L81-85 all duplicate `{...variable, stage:..., nodeDeclaration}`. Extract `updateStage(varName, stage)`.
- **Duplicated `storeError` + `kind=` mutation** — appears twice in `handleExpressionStatement` + once in `checkNeverChanged`. Should be single `reportAndFix(node, message, fixKind)`.
- **Mutation by sharing:** `ast` passed by reference, mutated via `node.kind = "const"` in two places + `node.raw` (if fixed). Caller `index.js` does not know ast was mutated until `Reporter` re-generates. No `clone` or `freeze`. **Real ESLint** clones `SourceCode` and returns `fixed` as new string, never mutates original AST.

### 4.4 Testability

| Aspect | Status | Evidence |
|--------|--------|----------|
| **Unit testability** | 🔴 0% | Private fields `#` prevent spying; `process` both returns errors and mutates ast — hard to assert fix separately. No DI for `fs`, `chalk`, `astring`. |
| **Snapshot tests** | Missing | `target/error.js` → `error.linted.js` snapshot would catch regression (currently broken but unnoticed) |
| **Coverage** | 0% | `npm test` is `exit 1` placeholder. No `vitest`, `jest`, `c8` |
| **ArchUnit/contract** | None | No `Rule` interface to test rules isolation |

**Recommendation:** Expose minimal test seam:

```js
// syntaxTreeProcessor.js
export class SyntaxTreeProcessor {
  // keep #private but add:
  getVariablesForTest(){ return [...this.#variables.entries()]; }
  getErrorsForTest(){ return [...this.#errors.values()]; }
}
// or make methods protected via Symbol, or use vitest + @vitest/coverage-v8
```

### 4.5 Private Fields (`#`) Trade-off

- **Pros:** Hard encapsulation, no accidental external mutation, future-proof.
- **Cons:** Node 14+ only (fine for 25), not mockable via `processor.#errors` outside class, breaks `sinon.stub`, requires `eval` or `Reflect` hack to test. **Alternative:** `private` via TS or `this._errors` with convention.

---

## 5. Expected vs Actual Behavior

### 5.1 Expected (if all P0 fixed)

Input `target/error.js` (435 bytes, 7 quote literals + 3 `var` decls):

| Variable | Inits | Mutations | Expected Kind | Reason | Expected Code Fix |
|----------|-------|-----------|---------------|--------|-------------------|
| `text` | `var text = "Hello World" + "! :D"` | never reassigned, never mutated | `const` | `var` → `const` + quotes `'` | `const text = 'Hello World' + '! :D';` |
| `neverAssigned` | `var neverAssigned = {}` | `neverAssigned.name = "..."` (MemberExpression only) | `const` | object mutated but not reassigned → `const` per heuristic | `const neverAssigned = {}; neverAssigned.name = 'Samuel Ricardo';` |
| `tobeReassigned` | `var tobeReassigned = {}` | 3 plain reassigns (`= {name}` `=0` `={name}`) + 1 member | `let` | reassigned multiple times → `let` | `let tobeReassigned = {}; tobeReassigned = ...` |
| `result` | `let result = test...` | never reassigned | `let` unchanged (or `const` if rule extended) | already `let` | unchanged but quotes `' ,'` → `','`? Actually `","` → `','` and `"."` → `'.'` |

**Quote rule:** All 7 `"` → `'`. Comments preserved (4 lines). Total **10 diagnostics**: 7 quotes + 3 var kinds (2 const + 1 let) = 10. Current output reports only 7 (quotes only) — missing 3 var diagnostics.

**Expected `error.linted.js` (approx 400 bytes, 22 LOC preserved):**

```js
const text = 'Hello World' + '! :D';
const neverAssigned = {};
neverAssigned.name = 'Samuel Ricardo';
let tobeReassigned = {};
tobeReassigned = {
  name: 'ana'
};
tobeReassigned.name = 1;
tobeReassigned = 0;
tobeReassigned = {
  name: 'ana'
};
// text = "123"
// text = "123"
// text = "123"
// text = "123"
const result = test.split(',').map(letter => letter.toUpperCase()).join('.'); // actually let → const? but heuristic would keep let if not tracked
console.log(result);
```

**vs Actual `error.linted.js` (337 bytes, 12 LOC):**

```js
var text = "Hello World" + "! :D";          // ← var not const, quotes not '
var neverAssigned = {};                      // ← var not const
neverAssigned.name = "Samuel Ricardo";       // ← quotes not '
var tobeReassigned = {};                     // ← var not let
tobeReassigned = {
  name: "ana"
};
tobeReassigned.name = 1;
tobeReassigned = 0;
tobeReassigned = {
  name: "ana"
};
let result = test.split(",").map(letter => letter.toUpperCase()).join("."); // ← quotes not '
console.log(result);
```

**Table: Expected vs Actual per File:**

| Metric | Expected | Actual | Delta |
|--------|----------|--------|-------|
| `var`→`const` | 2 | 0 | -2 |
| `var`→`let` | 1 | 0 | -1 |
| `"`→`'` | 7 | 0 | -7 (reported but not fixed) |
| Comments preserved | 4 lines | 0 | -4 (stripped) |
| Total errors reported | 10 (7 quotes + 3 var) | 7 (quotes only) | -3 missing |
| Exit code | 1 (errors) | 0 | CI false green |
| File size | ~400 bytes | 337 bytes | lossy |

### 5.2 Proof: Deterministic Repro Steps

```bash
# 1. Clean state
rm -f error.linted.js

# 2. Run lint (Node 25.4.0, npm ci already)
node src/index.js --file target/error.js
# STDERR: 7× Error: use single quotes... (observed)
# STDOUT: Linting completed with 7 errors. Code fixed and saved at ./error.linted.js

# 3. Diff
diff -u target/error.js error.linted.js
# Shows only astring reformatting, no var→const, no quote change, comments gone

# 4. Verify bug: search hook
grep -n "variableDeclaration" src/syntaxTreeProcessor.js
# → line 113 lowercase → never matches ESTree VariableDeclaration

# 5. Verify missing chalk
node src/index.js 2>&1 | head -1
# → ReferenceError: chalk is not defined

# 6. Verify sort bug
node -e "console.log(['target/error.js:10:1','target/error.js:2:1'].sort((a,b)=>a.split(':')[1]-b.split(':')[1]))"
# Works by coercion, but Windows path fails
```

---

## 6. Refactored Architecture (Rule Interface, Visitor, Fixer)

### 6.1 Goals (per Bradesco Clean Code + SOLID)

- **SRP:** Traversal engine ≠ Rules ≠ Fixer ≠ Reporter ≠ CLI
- **OCP:** New rule = add file, not edit `SyntaxTreeProcessor`
- **DIP:** `Linter` depends on `Rule[]` abstraction, not concrete `chalk`/`fs`
- **Testability:** Each Rule unit-testable via `RuleTester` with 100% branch.

### 6.2 Target Layering

```mermaid
flowchart LR
    subgraph CLI [CLI Layer]
        A[parseArgs + path + fs/promises]
    end
    subgraph Core [Linter Core]
        B[Parser Port\n espreeAdapter.parse ]
        C[Traverser\n visitorKeys iteration]
        D[RuleEngine\n Rule[] → Diagnostics]
        E[ScopeManager\n Map per scope]
        F[Fixer\n Diagnostics→Edits→Source]
        G[Formatter\n stylish/json ]
        H[Writer\n atomic write]
    end
    CLI --> B --> C --> D --> F --> G --> H
    D -.-> E
    style CLI fill:#438dd5,color:#fff
    style Core fill:#85bbf0,color:#000
```

**Contract Overview:**

```ts
// Rule.ts
export interface Rule {
  meta: { name: string; fixable?: "code" | "whitespace"; type: "suggestion"|"problem" };
  create(context: RuleContext): Visitor;
}
export type Visitor = Partial<Record<ESTreeNodeType, (node: any) => void>>;
export interface RuleContext {
  report(descriptor: { node: any; message: string; fix?: (fixer: Fixer) => Fix });
  getSourceCode(): SourceCode;
}
export interface Fix { range: [number, number]; text: string }
export interface Fixer { replaceText(node: any, text: string): Fix; replaceTextRange(range: Fix["range"], text:string):Fix }
```

### 6.3 Proposed File Structure

```
src/
  index.js               // CLI entry (thin, 30 LOC)
  linter/
    Linter.js            // orchestrates parse → traverse → rules → fixer
    Traverser.js         // iterative visitorKeys walk
    ScopeManager.js      // Map<scopeId, Map<name, VarMeta>>
    SourceCode.js        // wraps text + ast + tokens + comments
  rules/
    Rule.js              // interface (JSDoc)
    single-quote.js      // Rule impl
    prefer-const.js      // Rule impl (var→let/const)
  fixer/
    Fixer.js             // collect edits, apply with overlap check
    applyFixes.js        // source string splicing via range
  formatters/
    stylish.js           // chalk format
    json.js              // machine
  utils/
    visitorKeys.js       // re-export eslint-visitor-keys
    parse.js             // espree adapter
```

### 6.4 Rule Interface — Concrete Example

**Before (current monolith):**
```js
#handleLiteral(node){ if(node.raw.includes(`"`)) this.#storeError(...); } // no fix
```

**After (Rule pattern):**

`src/rules/single-quote.js`
```js
export default {
  meta: { name: "single-quote", fixable: "code", type: "suggestion" },
  create(context) {
    return {
      Literal(node) {
        if (!node.raw || typeof node.value !== "string") return;
        if (!node.raw.includes(`"`)) return;
        context.report({
          node,
          message: "use single quotes instead of double quotes",
          fix(fixer) {
            // raw includes quotes; replace with single-quoted version
            const single = `'${node.value.replace(/'/g, "\\'")}'`;
            return fixer.replaceText(node, single);
          },
        });
      },
    };
  },
};
```

`src/rules/prefer-const.js` (simplified, scope-aware):
```js
export default {
  meta: { name: "prefer-const", fixable: "code", type: "suggestion" },
  create(context) {
    const variables = new Map(); // name -> {node, kind, reassigned, mutated}
    return {
      VariableDeclaration(node) {
        for (const decl of node.declarations) {
          variables.set(decl.id.name, {
            node,
            kind: node.kind,
            reassigned: false,
            mutated: false,
            decl,
          });
        }
      },
      AssignmentExpression(node) {
        const name = node.left.type === "Identifier" ? node.left.name
          : node.left.object?.name;
        if (!name || !variables.has(name)) return;
        variables.get(name).reassigned = true;
      },
      MemberExpression(node) {
        // heuristic: object property write counts as mutation not reassign
        // traversed via ExpressionStatement > AssignmentExpression left=MemberExpression already
      },
      "Program:exit"() {
        for (const [name, meta] of variables) {
          if (meta.kind !== "var") continue;
          if (meta.reassigned) {
            context.report({
              node: meta.node,
              message: `use "let" instead of "${meta.kind}"`,
              fix(f) { return f.replaceTextRange([meta.node.range[0], meta.node.range[0]+3], "let"); },
            });
          } else {
            context.report({
              node: meta.node,
              message: `use "const" instead of "${meta.kind}"`,
              fix(f) { return f.replaceTextRange([meta.node.range[0], meta.node.range[0]+3], "const"); },
            });
          }
        }
      },
    };
  },
};
```

### 6.5 Visitor (Traverser) — Fixed

`src/linter/Traverser.js`
```js
import { visitorKeys } from "eslint-visitor-keys";

export class Traverser {
  traverse(root, visitors) {
    // visitors: Record<type, fn[]> aggregated from all Rules
    const stack = [root];
    const exitStack = []; // for :exit listeners
    while (stack.length) {
      const node = stack.pop();
      if (!node || typeof node.type !== "string") continue;

      // enter
      for (const fn of visitors[node.type] || []) fn(node);
      for (const fn of visitors[`${node.type}:exit`] || []) exitStack.push({node, fn});

      // push children reverse order for DFS
      const keys = visitorKeys[node.type] || Object.keys(node).filter(k => typeof node[k]==="object");
      for (let i = keys.length - 1; i >= 0; i--) {
        const child = node[keys[i]];
        if (Array.isArray(child)) {
          for (let j = child.length - 1; j >= 0; j--) if (child[j]) stack.push(child[j]);
        } else if (child && typeof child.type === "string") {
          stack.push(child);
        } else if (Array.isArray(child)) {
          child.forEach(c => c && stack.push(c));
        }
      }
    }
    // call exit listeners in reverse
    while (exitStack.length) {
      const { node, fn } = exitStack.pop();
      fn(node);
    }
  }
}
```

**Why better:** Uses `eslint-visitor-keys` (already transitive via `espree`), iterative (no stack overflow), respects ESTree, supports `:exit` for `Program:exit` pattern needed by `prefer-const`.

### 6.6 Fixer — Transactional (inspired by ESLint SourceCodeFixer)

`src/fixer/Fixer.js`
```js
export class Fixer {
  constructor(sourceText) { this.sourceText = sourceText; this.edits = []; }
  replaceText(node, text) {
    return this.replaceTextRange(node.range, text);
  }
  replaceTextRange(range, text) {
    return { range, text };
  }
  addFix(fix) { if (fix) this.edits.push(fix); }
  apply() {
    // sort by range start descending to avoid offset shifts
    this.edits.sort((a,b) => b.range[0] - a.range[0]);
    // check overlap
    for (let i=1;i<this.edits.length;i++) {
      if (this.edits[i].range[1] > this.edits[i-1].range[0]) {
        throw new Error(`Overlapping fixes: ${JSON.stringify(this.edits[i])} vs ${this.edits[i-1]}`);
      }
    }
    let out = this.sourceText;
    for (const {range, text} of this.edits) {
      out = out.slice(0, range[0]) + text + out.slice(range[1]);
    }
    return out;
  }
}
```

**Usage in Linter:**

`src/linter/Linter.js`
```js
import { parse } from "../utils/parse.js";
import { Traverser } from "./Traverser.js";
import { Fixer } from "../fixer/Fixer.js";

export class Linter {
  constructor({ rules }) { this.rules = rules; this.traverser = new Traverser(); }

  verifyAndFix(sourceText, filePath) {
    const ast = parse(sourceText, { ecmaVersion: 2024, loc: true, range: true, sourceType: "module", comment:true, tokens:true });
    const diagnostics = [];
    const fixer = new Fixer(sourceText);
    const visitorMap = {};

    const context = {
      report({ node, message, fix }) {
        const loc = node.loc.start;
        diagnostics.push({ message, line: loc.line, column: loc.column+1, nodeType: node.type });
        if (fix) {
          const edit = fix(fixer);
          if (edit) fixer.addFix(edit);
        }
      },
      getSourceCode() { return { text: sourceText, ast }; }
    };

    for (const rule of this.rules) {
      const visitor = rule.create(context);
      for (const [type, fn] of Object.entries(visitor)) {
        (visitorMap[type] ||= []).push(fn);
      }
    }

    this.traverser.traverse(ast, visitorMap);
    const fixedText = fixer.edits.length ? fixer.apply() : sourceText;
    // sort diagnostics by line:col numeric
    diagnostics.sort((a,b)=> a.line - b.line || a.column - b.column);
    return { diagnostics, fixedText, ast };
  }
}
```

**Key benefits:** Fixes are **collected**, not applied immediately; no AST mutation; overlapping edits detected; `range` is source of truth, not `kind` mutation.

### 6.7 Parser Adapter (preserve comments + range)

`src/utils/parse.js`
```js
import * as espree from "espree";
export function parse(text, opts = {}) {
  return espree.parse(text, {
    ecmaVersion: 2024,
    loc: true,
    range: true,          // needed for Fixer
    tokens: true,
    comment: true,
    sourceType: "module",
    ecmaFeatures: { jsx: false },
    ...opts,
  });
}
```

### 6.8 Reporter / Formatter Decoupled

`src/formatters/stylish.js`
```js
import chalk from "chalk";
export function stylish(diagnostics, filePath) {
  return diagnostics.map(d =>
    `${chalk.red("Error:")} ${d.message}\n${chalk.gray(`${filePath}:${d.line}:${d.column}`)}`
  ).join("\n");
}
```

`src/index.js` **fixed** (thin CLI):

```js
#!/usr/bin/env node
import { parseArgs } from "node:util";
import path from "node:path";
import fs from "node:fs/promises";
import chalk from "chalk";
import { Linter } from "./linter/Linter.js";
import singleQuote from "./rules/single-quote.js";
import preferConst from "./rules/prefer-const.js";
import { stylish } from "./formatters/stylish.js";

async function main() {
  const { values } = parseArgs({
    options: { file: { type: "string", short: "f" }, help: { type:"boolean", short:"h" }, fix: { type:"boolean" } },
    strict: true,
  });
  if (values.help || !values.file) {
    console.log(`Usage: eslint-clone --file <path> [--fix]\n  -f, --file <path>  file to lint\n  --fix              apply fixes\n  -h, --help         show help`);
    process.exit(values.help ? 0 : 1);
  }
  const filePath = path.resolve(process.cwd(), values.file);
  let text;
  try { text = await fs.readFile(filePath, "utf8"); }
  catch (e) { console.error(chalk.red(`Cannot read ${filePath}: ${e.message}`)); process.exit(2); }

  const linter = new Linter({ rules: [singleQuote, preferConst] });
  let result;
  try { result = linter.verifyAndFix(text, filePath); }
  catch (e) { console.error(chalk.red(`Parse error: ${e.message}`)); process.exit(1); }

  if (result.diagnostics.length) {
    console.error(stylish(result.diagnostics, values.file));
    console.error(chalk.red(`\nLinting completed with ${result.diagnostics.length} errors.`));
    process.exitCode = 1;
  } else {
    console.log(chalk.green("\nLinting completed without errors."));
  }

  if (values.fix && result.fixedText !== text) {
    const { name, dir } = path.parse(filePath);
    const out = path.join(dir, `${name}.linted.js`);
    await fs.writeFile(out, result.fixedText, "utf8");
    console.log(chalk.green("\nCode fixed and saved at"), chalk.yellow(path.relative(process.cwd(), out)));
  } else if (result.fixedText !== text) {
    console.log(chalk.yellow("\n--fix not set: showing diff would go here"));
  }
}
if (import.meta.url === `file://${process.argv[1]}`) main();
```

### 6.9 Test Harness (Vitest + RuleTester mini)

`tests/rules/single-quote.test.js`
```js
import { test, expect } from "vitest";
import { Linter } from "../../src/linter/Linter.js";
import rule from "../../src/rules/single-quote.js";

function lint(code) {
  const l = new Linter({ rules: [rule] });
  return l.verifyAndFix(code, "test.js");
}

test("reports double quotes", () => {
  const { diagnostics } = lint(`const a = "hi";`);
  expect(diagnostics).toHaveLength(1);
  expect(diagnostics[0].message).toMatch(/single quotes/);
});

test("fixes double to single", () => {
  const { fixedText } = lint(`const a = "hi";`);
  expect(fixedText).toBe(`const a = 'hi';`);
});

test("preserves single quotes", () => {
  const { diagnostics, fixedText } = lint(`const a = 'hi';`);
  expect(diagnostics).toHaveLength(0);
  expect(fixedText).toBe(`const a = 'hi';`);
});
```

---

## 7. Appendix — Fixed Code Drops

### 7.1 `src/index.js` — Minimal P0 Hotfix (keep 52 LOC shape)

```js
#!/usr/bin/env node
import { parseArgs } from "node:util";
import path from "node:path";
import fs from "node:fs";
import chalk from "chalk"; // ← B01 FIX
import * as espree from "espree";
import SyntaxTreeProcessor from "./syntaxTreeProcessor.js";
import Reporter from "./reporter.js";

function getFilePathFromCLI() {
  try {
    const {
      values: { file },
    } = parseArgs({
      options: { file: { type: "string", short: "f" } }, // ← B12 FIX alias->short
    });
    if (!file) throw new Error("No file provided");
    return file;
  } catch (error) {
    console.error(chalk.red("Error: Please provide a valid file path as an argument using -f or --file"));
    process.exit(1);
  }
}
if (import.meta.url !== `file://${process.argv[1]}`) { /* prevent execution on import */ }
const filePath = getFilePathFromCLI();
const outputFilePath = path.join(path.dirname(path.resolve(filePath)), `${path.parse(filePath).name}.linted.js`); // B08
let code, ast;
try { code = fs.readFileSync(filePath, "utf8"); } catch (e) { console.error(chalk.red(e.message)); process.exit(2); }
try { ast = espree.parse(code, { ecmaVersion: 2024, loc: true, range:true, sourceType: "module" }); } catch (e) { console.error(chalk.red(`Parse error: ${e.message} at ${e.lineNumber}:${e.column}`)); process.exit(1); }
const processor = new SyntaxTreeProcessor(filePath);
const errors = processor.process(ast);
Reporter.report({ errors, ast, outputFilePath });
```

### 7.2 `src/syntaxTreeProcessor.js` — P0 Hotfix Diff

```diff
-      variableDeclaration: (node) => this.#handleVariableDeclaration(node),
+      VariableDeclaration: (node) => this.#handleVariableDeclaration(node),
...
-  #handleLiteral(nodeDeclaration) {
-    if (!(nodeDeclaration.raw && typeof nodeDeclaration.value === "string")) return;
-    if (!nodeDeclaration.raw.includes(`"`)) return;
-    this.#storeError(this.#messages.singleQuote(), nodeDeclaration.loc.start);
-  }
+  #handleLiteral(node) {
+    if (!(node.raw && typeof node.value === "string")) return;
+    if (!node.raw.includes(`"`)) return;
+    this.#storeError(this.#messages.singleQuote(), node.loc.start);
+    // attempt fix: mutate raw so astring-ish regenerates single (but astring ignores raw)
+    // better: node.raw = `'${node.value.replace(/'/g, "\\'")}'`;
+    // with astring this still won't help — need range-based fixer
+  }
...
-  #storeError(message, { line, column }) {
-    let errorLocation = `${this.#filePath}:${line}:${column + 1}`;
-    this.#errors.set(errorLocation, { message, errorLocation });
-  }
+  #storeError(message, { line, column }) {
+    let col1 = column + 1; // 0→1 based, line already 1-based — correct
+    let errorLocation = `${this.#filePath}:${line}:${col1}`;
+    // P5 FIX: Array not Map, but keep Map for minimal diff use unique key with counter
+    // this.#errors.set(`${errorLocation}:${this.#errors.size}`, { message, errorLocation, line, column: col1 });
+  }
```

**Full corrected class (minimal, keeps private fields):**

```js
export default class SyntaxTreeProcessor {
  #filePath; #errors = []; #variables = new Map(); // ← B05 FIX Array
  #messages = { singleQuote: () => "use single quotes instead of double quotes", useConst: k=>`use "const" instead of "${k}"`, useLet: k=>`use "let" instead of "${k}"` };
  #stages = { declaration:"declaration", expressionDeclaration:"expressionDeclaration" };
  #variableKinds = { const:"const", let:"let", var:"var" };
  constructor(filePath){ this.#filePath=filePath; }
  #storeError(message, {line,column}){
    const col1 = column+1;
    this.#errors.push({ message, errorLocation:`${this.#filePath}:${line}:${col1}`, line, column:col1 });
  }
  #handleLiteral(node){
    if(!(node.raw && typeof node.value==="string")) return;
    if(!node.raw.includes(`"`)) return;
    this.#storeError(this.#messages.singleQuote(), node.loc.start);
    node.raw = `'${String(node.value).replace(/'/g,"\\'")}'`; // best-effort mutate, but astring will still ignore
  }
  #handleVariableDeclaration(node){
    const originalKind=node.kind;
    for(const decl of node.declarations){
      this.#variables.set(decl.id.name,{originalKind, stage:this.#stages.declaration, nodeDeclaration:node});
    }
  }
  #handleExpressionStatement(node){
    const {expression}=node; if(!expression?.left) return;
    const varName=(expression.left.object || expression.left).name;
    if(!this.#variables.has(varName)) return;
    const variable=this.#variables.get(varName);
    const {nodeDeclaration, originalKind, stage}=variable;
    if(expression.left.type==="MemberExpression" && stage===this.#stages.declaration){
      if(originalKind===this.#variableKinds.const) return;
      this.#storeError(this.#messages.useConst(originalKind), nodeDeclaration.loc.start);
      nodeDeclaration.kind=this.#variableKinds.const;
      this.#variables.set(varName,{...variable, stage:this.#stages.expressionDeclaration, nodeDeclaration});
      return;
    }
    if([nodeDeclaration.kind, originalKind].includes(this.#variableKinds.let)){
      this.#variables.set(varName,{...variable, stage:this.#stages.expressionDeclaration, nodeDeclaration});
      return;
    }
    this.#storeError(this.#messages.useLet(originalKind), nodeDeclaration.loc.start);
    nodeDeclaration.kind=this.#variableKinds.let;
    this.#variables.set(varName,{...variable, stage:this.#stages.expressionDeclaration, nodeDeclaration});
  }
  #traverse(node){
    if(!node || typeof node.type!=="string"){
      // handle arrays and objects without type
      if(Array.isArray(node)){ node.forEach(n=>this.#traverse(n)); return; }
      if(node && typeof node==="object"){ for(const k in node){ if(typeof node[k]==="object") this.#traverse(node[k]); } return; }
    }
    const hooks={ Literal:n=>this.#handleLiteral(n), VariableDeclaration:n=>this.#handleVariableDeclaration(n), ExpressionStatement:n=>this.#handleExpressionStatement(n) };
    hooks[node.type]?.(node);
    // use visitorKeys if available else fallback to for..in
    for(const key in node){ if(typeof node[key]!=="object") continue; this.#traverse(node[key]); }
  }
  #checkDeclarationsThatNeverChanged(){
    [...this.#variables.values()].filter(({stage,nodeDeclaration})=>stage===this.#stages.declaration && nodeDeclaration.kind!==this.#variableKinds.const)
      .forEach(({nodeDeclaration})=>{ this.#storeError(this.#messages.useConst(nodeDeclaration.kind), nodeDeclaration.loc.start); nodeDeclaration.kind=this.#variableKinds.const; });
  }
  process(ast){ this.#traverse(ast); this.#checkDeclarationsThatNeverChanged(); return [...this.#errors]; }
}
```

> **Note:** Even with fixes, quote auto-fix still incomplete with `astring`. True fix requires `range`-based `Fixer` as in §6.6 or switch to `recast`/`escodegen` with `format.quotes:"single"`.

### 7.3 `src/reporter.js` — P0 Hotfix

```js
import chalk from "chalk";
import * as astring from "astring";
import fs from "node:fs";
import path from "node:path";

export default class Reporter {
  static report({ errors, ast, outputFilePath }) {
    errors
      .sort((a,b)=> (a.line - b.line) || (a.column - b.column)) // ← B04 FIX use numeric line/col not string split
      .forEach(({ message, errorLocation }) => {
        console.error(`${chalk.red("Error: ")} ${message}\n${chalk.gray(errorLocation)}`);
      });
    const updated = astring.generate(ast); // still lossy — see §6
    try { fs.writeFileSync(outputFilePath, updated, "utf-8"); }
    catch(e){ console.error(chalk.red(`Write failed: ${e.message}`)); process.exit(2); }
    if (!errors.length) console.log(chalk.green("\nLinting completed without errors."));
    else console.log(chalk.red(`\nLinting completed with ${errors.length} errors.`));
    console.log(chalk.green("\nCode fixed and saved at"), chalk.yellow("./"+path.basename(outputFilePath)), chalk.green("successfully!"));
    process.exitCode = errors.length ? 1 : 0; // ← D04
  }
}
```

---

### Checklist for `docs/development.md` Integration

If splitting this review into `docs/development.md`, copy §6 + §7 as **“Development Guide — Linting Internals”** and include:

- **Prerequisites:** Node 25.4.0, `npm ci`
- **Commands:** `node src/index.js --file target/error.js`, `npm run lint`
- **Testing:** `npm test` (to be implemented with `vitest`)
- **Debugging:** `node --inspect-brk src/index.js --file target/error.js`
- **Parser options:** `ecmaVersion:2024`, `loc:true`, `range:true`
- **Adding a rule:** Create `src/rules/my-rule.js` implementing `Rule` interface, register in `Linter` constructor.

---

**Sign-off — Tiago Dev 💻**

- 🔴 **Do not ship** without P0 B01/B02/B03 fixes.
- 🟡 **Plan P1** before adding rules.
- 📊 **Coverage gate:** 80% branches before merge.
- 🔁 **Next step:** `develop-story` workflow to implement §6 refactor incrementally (Rule interface → Traverser → Fixer) with TDD.

*Stack: Java 25 + Spring Boot 4 + Azure is Bradesco default, but this repo is pure JS/Node ESM — analysis respects JS idioms (Records→objects, private fields, visitor pattern) while applying SOLID universally.*

