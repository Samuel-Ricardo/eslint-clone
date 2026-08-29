# ⚙️ Configuration — eslint-clone

> **Today: none. Zero config: you pass `--file` and the two rules run. That is intentional for the 238-LOC teaching path — but untenable for reuse.**

---

## 1. Current State — No Config (v1.0.0)

| Dimension | How it works today | Hard-coded values |
|-----------|--------------------|-------------------|
| **Config file** | None — no `eslint-clone.config.js`, no `.eslintrc`, no `package.json` eslint block | — |
| **Rule selection** | Both rules always on | `single-quote` + `prefer-const/let` |
| **Parser options** | Inline in `src/index.js:39` | `ecmaVersion:2024, loc:true, sourceType:"module"` |
| **Output path** | `path.join(cwd, basename(file,".js")+".linted.js")` | Flat in cwd, always |
| **Severity** | Always error + auto-mutate | No warn/off |
| **Glob / ignores** | Single `--file`, no expands | No `**/*.js`, no `node_modules` ignore |

**Implications:** every consumer who wants `semi:always` or `JSX` or `ts` or a different `cwd` must fork the repo — OCP violation per Wilson §6.

This cut is **ADR-006 (No Config / Plugin System — Accepted as scope cut)**. Trade-off: simplicity for demo vs zero extensibility. ADR says evolve if stakeholder wants embed (see `discovery.md` §9).

---

## 2. ESLint Flat Config (What Real ESLint Did in v9)

*You must understand this before adding config — otherwise you'll re-introduce `.eslintrc` legacy.*

```js
// eslint.config.js — the canonical 2025 contract
import js from "@eslint/js"
import globals from "globals"

export default [
  js.configs.recommended,
  {
    files: ["**/*.js"],
    ignores: ["dist/**"],
    languageOptions: {
      ecmaVersion: "latest",
      sourceType: "module",
      globals: globals.browser,
      parser: espree, // or "@typescript-eslint/parser"
      parserOptions: { ecmaFeatures: { jsx: true } }
    },
    linterOptions: { reportUnusedDisableDirectives: true },
    plugins: { import, react },
    rules: {
      "prefer-const": "error",
      "quotes": ["error", "single", {avoidEscape: true}],
      "semi": ["error", "always"]
    },
    settings: { react: { version: "19" } }
  },
  { // override
    files: ["**/*.test.js"],
    languageOptions: { globals: globals.jest }
  }
]
```

Key: **array of objects** with `files/ignores/languageOptions/linterOptions/plugins/rules/settings` per object — cascading, order-sensitive, `defineConfig()` helper.

Source: [eslint.org/docs/latest/use/configure/configuration-files](https://eslint.org/docs/latest/use/configure/configuration-files)

---

## 3. Proposal — Minimal `eslint-clone.config.js` (H2, Gated)

> **STOP:** Do not implement before **Phase 0–1** done (P0 bugs + 80% coverage). Do not implement before **discovery.md §13** validation names a browser/embed consumer.

### 3.1 File Contract (if validated)

```js
// eslint-clone.config.js — opinionated, 3 rules only
export default {
  // only JS files, no TS/JSX yet — keep wedge tiny
  languageOptions: {
    ecmaVersion: "latest", // was 2024 hard-coded → now config-driven
    sourceType: "module"   // "module" | "script"
  },
  rules: {
    // value = "off" | "warn" | "error"
    // options mirror ESLint's schema partially for teaching parity
    quotes: ["error", "single", { avoidEscape: true }],
    "prefer-const": "error", // implies no-var heuristic
    semi: ["error", "always"] // third rule to prove Rule seam
  },
  // No plugin/extends/ignores in first cut — add only if consumer needs them
}
```

**Pragmatic alternative (zero file):** CLI flags as config — `-q "single" --fix`. But flags don't compose, go with file for teachability.

### 3.2 Loading Strategy

```js
// src/config/loader.js (proposed, H2)
import { pathToFileURL } from "node:url"
import path from "node:path"

export async function loadConfig(cwd = process.cwd()){
  for(const candidate of ["eslint-clone.config.js", "eslint-clone.config.mjs"]){
    const p = path.join(cwd, candidate)
    try{
      const mod = await import(pathToFileURL(p).href)
      return { ...defaultConfig, ...(mod.default ?? mod) }
    } catch(e){
      if(e.code !== "ERR_MODULE_NOT_FOUND") throw e
    }
  }
  return defaultConfig // zero-config fallback
}

export const defaultConfig = {
  languageOptions: { ecmaVersion: "latest", sourceType: "module" },
  rules: { quotes: ["error","single"], "prefer-const": "error" }
}
```

- **Fallback:** `defaultConfig` = today's behavior (no file → lint with built-ins).
- **Merge:** one level only; no cascade in first cut.
- **Validation:** `schema: {quotes: ["error","single"|"double"]}` — throw on unknown rule.

### 3.3 CLI Flags → Config Mapping

| CLI | Config key | Today | H2 |
|-----|------------|-------|----|
| `--fix` | `rules.*` with fix | always mutate | only if `--fix` + rule `fixable:"code"` |
| `--fix-dry-run` | — | none | print diff, don't write |
| `--format json\|stylish` | formatter | always stylish | pluggable |
| `--no-color` | — | none | respect `NO_COLOR` |
| `--config <path>` | loader | n/a | custom config path |

---

## 4. Rule Registry Proposal (H2)

*Today: `SyntaxTreeProcessor` God class with private `#handle*`. Adding a rule = editing hook map → OCP violation.*

**Target contract** (mirrors ESLint `Rule` for teachability):

```ts
// src/rules/rule.ts — type seam
export type Context = {
  report(opts:{ node: Node; message:string; messageId?:string; fix?: (fixer:Fixer)=>Edit }): void
  sourceCode: { text:string; getText(node:Node):string }
  options: unknown[]
}

export type Fixer = {
  replaceText(node: Node, text:string): Edit
  replaceTextRange(range:[number,number], text:string): Edit
  insertTextAfter(node:Node, text:string): Edit
}

export type Rule = {
  meta: {
    type: "problem"|"suggestion"|"layout";
    docs: { description: string; url?: string };
    fixable?: "code"|"whitespace";
    schema?: JSONSchema;
    hasSuggestions?: boolean;
  }
  create(ctx: Context): Visitor
}

export type Visitor = Partial<Record<NodeType, (node: Node) => void>>
```

**Registry:**

```js
// src/rules/index.js
import quotes from "./quotes.js"
import preferConst from "./prefer-const.js"
import semi from "./semi.js" // proves seam with third rule

export const rules = { quotes, "prefer-const": preferConst, semi }
```

**Linter core:**

```js
// src/core/linter.js (H2)
export function verify(code, config, visitorKeys){
  const ast = espree.parse(code, {ecmaVersion: config.languageOptions.ecmaVersion, loc:true, range:true, comment:true})
  const diagnostics = []
  const fixes = []
  const ctx = { report(o){ diagnostics.push(o); if(o.fix) fixes.push(o.fix(createFixer())) }, ... }
  // run traverse once, dispatch to rule visitors
  traverse(ast, buildVisitorMap(rules, ctx))
  // fixes applied transactionally (sorted, overlap rejected)
  const fixed = applyFixes(code, fixes)
  return { diagnostics, fixed, ast }
}
```

**Why 3rd rule `semi`?** Proves OCP: adding `semi:always` should be **one file + one entry in `rules`**, zero edits to `SyntaxTreeProcessor`. Lesson for workshop.

---

## 5. Config vs Hard-Coding — Decision Table

| Need | Hard-coded (today) | H2 configurable | Cost |
|------|-------------------|-----------------|------|
| `ecmaVersion: latest` vs `2024` | 2024 frozen | import from config | 1 h parser option plumbing |
| `single` vs `double` quotes | always `single` | `quotes: ["error","double"]` | 2 h + `avoidEscape` |
| `no-var` vs `prefer-const` | heuristic built-in | `prefer-const: "off"` | 1 h severity + `fixable` |
| Output path | `cwd/*.linted.js` | `--out` + `files` globs | 4 h `fast-glob` + writer |
| Ignores | none | `ignores: ["dist/**"]` | 2 h glob filter |

**Recommendation for H0 toy (no config yet):** Keep hard-coded but document hard codes in this page. **Freeze at 2 rules**. Add config only if embed wedge validated (H2).

---

## 6. Future: Flat Config Parity (H3, only if `microlint/browser` ships)

- Per-file overrides: `{files: ["**/*.test.js"], rules: {quotes: "off"}}` — requires file-aware `verify`.
- `plugins:` loader — dynamic `import(pluginPath)` with risk (sandbox, dep). Not needed for 3-rule wedge.
- `extends:` via `defineConfig` helper — just array spread.
- `languages:` (ESLint v9) — JS only today; adding `markdown/gfm` processors later.

All **out of scope** until `lint(code)` browser embed ships and consumer names a need. See `roadmap.md` H3 gate.

---

*See: `discovery.md` §5.4 (flat config), `adr/ADR-006` (scope cut), `architecture.md` §14 (Roadmap), `api.md` (verify contract).*
