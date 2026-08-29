# ADR-007 — Runtime & Module System: ESM (`type:module`), `node:util parseArgs`, Single-File CLI

| Field | Value |
|-------|-------|
| **Status** | **Accepted** |
| **Date** | 2024-03-30 (`596ff76` setup bin, `d87f5eb` parseArgs, `72baae6` type:module) · Reviewed 2026-08-29 |
| **Deciders** | Samuel Ricardo, Wilson |
| **Scope** | `package.json` (`type:module`, `bin`, `engines` implicit), `src/index.js` (ESM imports, `parseArgs`) |

## Context

Project needs `bin` entry for `npx eslint-clone` and module system for `espree`/`chalk`. Environment is Node 25.4.0 (npm 11.7.0). Options:

- **Module:** `type:commonjs` (legacy `require`) vs `type:module` (native ESM `import`).
- **CLI parser:** `node:util parseArgs` (Node ≥18 built-in) vs `yargs` / `commander` (feature-rich, but dep).
- **Invocation:** Single file (`--file <path>`) vs glob (`eslint .`).

Constraint: Minimize deps, stay modern, align with `chalk@5` which is ESM-only. Want `bin` → `src/index.js` with shebang? Actually `package.json bin: {"eslint-clone":"src/index.js"}` expects `#!/usr/bin/env node` shebang at top — missing (but `npx` still works via `node`?).

## Decision

**Adopt ESM + built-in `parseArgs` + single-file mode:**

- `package.json: { "type":"module", "bin":{"eslint-clone":"src/index.js"} }`
- `src/index.js`:

```js
import { parseArgs } from "node:util";
import path from "node:path";
import fs from "node:fs";
import * as espree from "espree";
...
function getFilePathFromCLI() {
  const {values:{file}} = parseArgs({options:{file:{type:"string", alias:"f"}}});
  if (!file) throw new Error("No file provided");
  return file;
}
const filePath = getFilePathFromCLI();
const outputFilePath = path.join(process.cwd(), `${path.basename(filePath, ".js")}.linted.js`);
```

- No `engines: {node:">=18"}` field, but implicit via `parseArgs`.
- No shebang `#!/usr/bin/env node` line in `src/index.js` (relies on `node src/index.js` or npm bin shim).
- Single file per run; output always `${basename}.linted.js` in `process.cwd()`.

## Consequences

### Positive

- **Modern stack:** ESM aligns with `chalk@5` ESM-only; no CJS interop shim.
- **Zero deps for CLI:** `parseArgs` removes need for `yargs` (saves ~200k).
- **Bin ready:** `npm link` / `npx` works; `scripts.lint: "eslint-clone --file target/error.js"` demo works.

### Negative

- **Missing `chalk` import + no shebang:** `src/index.js` needs `#!/usr/bin/env node` at top for direct `./src/index.js` execution; currently only works via `node src/index.js`. Not executor-portable.
- **Single file limitation:** Real ESLint lints `**/*.js` with `--ext`, `.eslintignore`, cache. Clone must be invoked per file — non-scalable for project.
- **Path handling bug (P1 D05):** `path.join(process.cwd(), `${path.basename(filePath, ".js")}.linted.js`)`:
  - `filePath` absolute vs relative: `process.cwd()+"/"+basename` loses directory info; `/a/b/foo.js` → `<cwd>/foo.linted.js` not `/a/b/foo.linted.js`.
  - `path.basename(file, ".js")` only strips `.js`, not `.jsx`, `.mjs`; `foo.mjs` → `foo.mjs.linted.js` double ext.
  - No `fs.existsSync` guard → silently overwrites existing `.linted.js`.
  - Should be `path.format({...path.parse(filePath), base: undefined, name: parsed.name + ".linted", ext: parsed.ext})` or simply `filePath.replace(/\.js$/, ".linted.js")` with dir preservation.
- **Sync I/O:** `readFileSync` / `writeFileSync` block event loop; for multi-file would need `fs/promises`.
- **Arg validation minimal:** `parseArgs` with `type:"string"` accepts any string, no `existsSync` check, no `isFile` check, no `--help` flag. `alias:"f"` should be `short:"f"` in newer Node? Actually `parseArgs` options now uses `short` not `alias` (alias deprecated?) — but works in Node 18?.
- **No `engines` declaration:** No `package.json engines: {"node":">=18"}` → user on Node 16 gets cryptic `ERR_UNKNOWN_BUILTIN_MODULE` or `parseArgs is not a function` instead of clear `engines` error via `npm`.
- **No top-level guard:** Code runs on import (`const filePath = getFilePathFromCLI()` at module top) → cannot be imported as library for tests; `import "./src/index.js"` triggers CLI side-effect.

## Trade-offs Explicit

| Dimension | ESM + parseArgs (chosen) | CJS + yargs (alt) | ESM + commander (alt) |
|-----------|--------------------------|-------------------|-----------------------|
| **Modernity** | ✅ Native ESM, no transpilation | 🔴 Legacy CJS | ✅ ESM + rich CLI |
| **Deps** | ✅ 0 for CLI | 🔴 + yargs heavy | 🔴 + commander |
| **Features** | 🔴 Single file, no help | ✅ Glob, help, validation | ✅ Help, subcommands |
| **Compat** | 🔴 Node ≥18 only, ESM-only | ✅ Node 12+ CJS | 🟡 Node ≥14 ESM |
| **Bin portability** | 🔴 No shebang | ✅ Shebang usual | ✅ Shebang |

## Alternatives Considered

1. **`yargs`:** Would provide `yargs .option("file", {demand, describe})` + `--help` + `check` validation + `coerce` file existence. Rejected for dep minimization.
2. **`commander`:** Similar, but still dep.
3. **Shebang + CJS:** Traditional `#!/usr/bin/env node` + `require`. Rejected because `chalk@5` forces ESM anyway.

## Recommendation (Wilson)

- **Immediate (P0/P1):**
  - Add shebang + `import chalk`:
    ```js
    #!/usr/bin/env node
    import chalk from "chalk";
    ```
  - Add `package.json` `engines: {"node": ">=18.0.0"}`.
  - Fix output path:
    ```js
    const parsed = path.parse(path.resolve(filePath));
    const outputFilePath = path.join(parsed.dir, `${parsed.name}.linted${parsed.ext}`);
    ```
  - Guard `if (import.meta.url === `file://${process.argv[1]}`)` or `if (process.argv[1] === fileURLToPath(import.meta.url))` to allow library import.

- **Strategic:**
  - Add `--help`, `--version`, `--fix` vs `--fix-dry-run`, `--format json|stylish`.
  - Switch to `fs/promises` + `Promise.all` for multi-file `eslint-clone target/**/*.js`.
  - Consider `picocolors` if ever need CJS fallback.

## References

- `package.json` `bin`, `type:module`, `engines` (missing).
- `src/index.js:1-52` CLI + sync I/O.
- Node `node:util` docs `parseArgs({options:{file:{type:"string", short:"f"}}})` — note `alias` vs `short`.
- Real ESLint CLI `lib/cli.js` with `glob`, `cache`, `ignore`.

---

*ADR-007 — Wilson: Azure-first N/A here, but “secure by design” still applies — path traversal guard and `engines` pinning are security/operability basics even for 52 LOC.*
