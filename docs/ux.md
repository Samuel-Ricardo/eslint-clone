# 🎨 UX & CLI Design — eslint-clone

> **Owner:** Sofia UX 🎨 + Paige Tech Writer 📝 · **Date:** 2026-08-29 · **Version:** 1.0.0 · **Method:** Nielsen Heuristics + WCAG 2.1 AA + Diátaxis · **Scope:** `node src/index.js --file target/error.js` + `Reporter` + `src/syntaxTreeProcessor.js` + README (2 lines before)

---

## 1. Executive TL;DR

| Dimension | Score | Verdict |
|-----------|-------|---------|
| **Discoverability** | 🔴 1/10 | No `--help`, no `--version`, no `--fix` flag, README empty |
| **Learnability** | 🔴 2/10 | Single flag `--file/-f` required, but error path crashes (`ReferenceError: chalk is not defined` in `src/index.js:24`) |
| **Error Prevention & Recovery** | 🔴 1/10 | Unhandled `ENOENT`, `SyntaxError`, `EACCES`; raw stack trace leaks internals |
| **Accessibility** | 🔴 2/10 | `chalk.red/gray/green/yellow` hard-coded, no `NO_COLOR`, `FORCE_COLOR`, or contrast check; info conveyed by color alone |
| **Efficiency** | 🟡 4/10 | Happy path works (7 errors) but always mutates + writes `.linted.js` even without `--fix` |
| **Trust** | 🔴 2/10 | Says "Code fixed and saved" even when output is **unchanged** (`error.linted.js` still contains `var` — bug B02) |

**Top 5 Fix-Now (P0):**

1. Add `import chalk from "chalk"` to `src/index.js` (crash on missing `--file` & `--help` path)
2. Implement `--help/-h`, `--version/-v` (parseArgs `strict:false` currently throws raw stack on unknown flag)
3. Separate **lint vs fix** → `--fix` opt-in, `--fix-dry-run`, never silently overwrite
4. Implement robust error handling + exit codes + human messages (file not found, parse error, no input)
5. Add `NO_COLOR`/`--no-color` + `chalk.supportsColor` check + symbol prefix (not color-only)

---

## 2. Persona & Scenario Map

| Persona | Goal | Context | Pain Today |
|---------|------|---------|------------|
| **Ana — Junior Frontend** | "Tell me what's wrong, fix it if easy" | Runs `npx eslint-clone --file app.js` first time, VS Code terminal | No help text, doesn't know `-f` alias, overwhelmed by raw stack on typo `--filee` |
| **Ricardo — Senior / CI** | Deterministic lint in CI, machine-readable | Needs `json` formatter, `--max-warnings 0`, exit code `1` on error | Always writes file + prints colors in CI logs, cannot run `--fix-dry-run`, exit always `0` or `1` on crash |
| **Maya — a11y user** | Uses screen reader + high-contrast + `NO_COLOR=1` | Windows Terminal, `prefers-contrast: more` | Red-on-black `2.9:1` fails WCAG AA, gray location `chalk.gray` invisible on light theme |
| **DevOps / Docker** | `docker run` with mounted volume | `Dockerfile` has `ENTRYPOINT` `tini → node` | No `--stdin`, no glob, single-file only |

**Edge cases catalogue:** `missing file` · `directory passed` · `empty file` · `binary file` · `syntax error JS` · `very large file (>1MB)` · `no args` · `--file` without value · `--file file1.js file2.js` · `permission denied` · `path with spaces/unicode` · `STDIN pipe` · `CI no TTY` · `piped to file 2>&1`

---

## 3. Live CLI Reproduction — Evidence

```bash
$ node src/index.js --help
ReferenceError: chalk is not defined
  at getFilePathFromCLI (src/index.js:24)
# expected: help screen

$ node src/index.js
ReferenceError: chalk is not defined  # same error masks friendly "Please provide --file"

$ node src/index.js --file missing.js
Error: ENOENT: no such file ...  # raw Node stack, not human

$ node src/index.js --file target/error.js
Error:  use single quotes instead of double quotes
target/error.js:1:12
... x7 total
Linting completed with 7 errors.
Code fixed and saved at ./error.linted.js successfully!  # lie: error.linted.js still var + "
```

*After correct behavior (post-H0):* `--help` shows usage, missing file shows `ENOENT` red + exit 2, `--file missing.js` never leaks stack, `error.linted.js` actually contains `const`/`let` + `'`, and exit code `1` gates CI.

---

## 4. Heuristic Evaluation (Nielsen)

| # | Heuristic | Score | Finding | Fix |
|---|-----------|-------|---------|-----|
| 1 | Visibility of system status | 🟡 | Prints `Linting completed with 7 errors` green/red but always `0` exit → CI cannot see status | `process.exitCode = errors.length ? 1 : 0` + `json` formatter |
| 2 | Match real world | 🟢 | `Error: use single quotes...` language matches ESLint `quotes` | Keep message, add `error code` `single-quote` |
| 3 | User control & freedom | 🔴 | Always writes `.linted.js` in `cwd` (no `--out`, no `--fix`) — overwrites silently | `--fix` opt-in + atomic write `tmp→rename` + `--out` |
| 4 | Consistency & standards | 🟠 | `chalk.red Error:` but `console.error` vs `console.log` mixed; no `stylish`/`json` standard | Split `Reporter` → `Formatter` port |
| 5 | Error prevention | 🔴 | `-f` alias broken (`alias` vs `short`), no `--help` to prevent typo | Fix `short:"f"`, add `--help`, use `commander`/`yargs` in H1 or improve parseArgs |
| 6 | Recognition over recall | 🔴 | Magic output path `./<basename>.linted.js` flat in cwd — loses directory, surprises user | Show `→ ./error.linted.js` absolute via `path.relative(cwd)` + `--out` flag |
| 7 | Flexibility & efficiency | 🔴 | Single file `--file`, no glob, no `--stdin`, no `fast-glob` | Add `fast-glob` + `fs/promises` batch in H2 |
| 8 | Aesthetic & minimal | 🟢 | Minimal `chalk` + `console` is lean for demo | Keep minimal but add `NO_COLOR` |
| 9 | Help users recognize/diagnose/recover | 🔴 | Raw `SyntaxError` stack leaks `espree` internals | Catch → `Parse error at 1:7 Unexpected end` human |
| 10 | Help & documentation | 🔴 | README 2 lines, no `--help` screen | `getting-started.md` + `README` Quickstart + `--help` screen |

---

## 5. Accessibility Audit (WCAG 2.1 AA for CLI)

| Issue | Fails | Fix |
|-------|-------|-----|
| **Color only** `chalk.red` vs `chalk.green` conveys success/error by hue alone | WCAG 1.4.1 Use of Color | Prefix with symbol: `✖ Error:` / `✔ Linting completed without errors.` + `chalk` |
| **Contrast** `chalk.red` on black `2.9:1` < 4.5:1 AA | WCAG 1.4.3 Contrast | Check `chalk.supportsColor`; on dark bg use `chalk.redBright` (4.6:1) |
| **Gray location** `chalk.gray` `#808080` invisible on light theme | WCAG 1.4.3 | Use `chalk.dim` + bold location or invert per `$TERM_BACKGROUND` |
| **`NO_COLOR` ignore** — spec `NO_COLOR=1` should disable | `no-color.org` + `FORCE_COLOR` | `if(process.env.NO_COLOR) chalk.level=0` + `--no-color` flag |
| **Screen reader** — errors split into two `console.error` lines (`message` + `errorLocation`) without semantic | WCAG 4.1.x | Single line: `Error: ... (target/error.js:1:12)` or `json` formatter |

**Implementation (suggested):**

```js
// src/reporter.js
import chalk from "chalk"
if (process.env.NO_COLOR) chalk.level = 0
const supportsColor = chalk.supportsColor?.level > 0

static formatError({message, errorLocation}){
  const prefix = supportsColor ? chalk.red("✖ Error:") : "✖ Error:"
  const loc = supportsColor ? chalk.gray(errorLocation) : errorLocation
  return `${prefix} ${message}\n${loc}`
}
```

---

## 6. CLI Design Proposal (H0 → H1)

### 6.1 Flags (H0 — minimal friendly)

```bash
eslint-clone --help
# Usage: eslint-clone --file <path> [--fix] [--format stylish|json] [--no-color] [--version] [--help]
#
# Options:
#   -f, --file <path>     File to lint (required, single file v0.1; glob in v0.2)
#       --fix             Write fixes to <path>.linted.js (or --out) — off by default
#       --fix-dry-run     Print diff without writing
#       --format <fmt>    stylish (default) | json | junit — for CI
#       --no-color        Disable chalk colors (also NO_COLOR=1)
#   -v, --version         Show version
#   -h, --help            Show this help
#
# Examples:
#   eslint-clone --file target/error.js              # lint only, stderr report
#   eslint-clone --file target/error.js --fix        # lint + write ./error.linted.js
#   eslint-clone --file src/app.js --format json > out.json  # machine-readable
```

### 6.2 Help Implementation (parseArgs)

```js
// src/index.js — H0 patch
import { parseArgs } from "node:util"
const { values } = parseArgs({
  options: {
    file: { type:"string", short:"f" },
    fix: { type:"boolean", default:false },
    "fix-dry-run": { type:"boolean", default:false },
    format: { type:"string", default:"stylish" },
    "no-color": { type:"boolean", default:false },
    help: { type:"boolean", short:"h", default:false },
    version: { type:"boolean", short:"v", default:false },
  },
  allowPositionals: false,
  strict: true, // now throws friendly on --filee typo -> catch
})
if (values.help) { console.log(HELP_TEXT); process.exit(0) }
if (values.version){ console.log(process.env.npm_package_version); process.exit(0) }
```

### 6.3 Interaction Specs

| Concern | H0 Fix | H1+ |
|---------|--------|-----|
| **Output path magic** | Keep `cwd/<basename>.linted.js` but **print absolute** via `path.relative(cwd, output)` + warn if overwriting | `--out <path>` + `--out-dir` for batch |
| **Atomic write** | `fs.writeFileSync(tmp+".tmp", code); fs.renameSync(tmp+".tmp", out)` | `fs/promises` |
| **Diff** | `diff -u target/error.js error.linted.js \| chalk` | `--fix-dry-run` with `diff` lib |
| **TTY** | `chalk.supportsColor` auto | `FORCE_COLOR=1` override |
| **Piping** | `eslint-clone --file a.js | cat` should not emit colors if not TTY | `NO_COLOR=1` |

---

## 7. Documentation UX (Information Architecture)

Every doc follows **Diátaxis quadrants** + Fluent style:

| Doc | Quadrant | Audience | Sofia/Paige Principle |
|-----|----------|----------|----------------------|
| `getting-started.md` | tutorial | 1st-time learner | 30-sec runnable path, both input & expected output |
| `rules.md` | explanation + reference | learner → contributor | Before/after table + state-machine mermaid |
| `api.md` | reference | implementer | Signature + invariants (idempotent) |
| `configuration.md` | how-to → reference | configurer | Hard-coded table → flat-config proposal |
| `architecture.md` | explanation | architect | C4 + decision trade-off |
| `testing.md` | tutorial (RuleTester) | tester | Pyramid + 58 cases ready to paste |

**Content rules (applies to all `docs/**/*.md`):**

- Headings `h1→h2→h3` no skip, table `<th>` present, images `alt`, mermaid `alt` paragraph after diagram, contrast 4.5:1, line 80ch max, generous whitespace.
- Code blocks always tagged `js`/`bash`/`json`, runnable, with filename caption, expected output adjacent.
- Voice: user-first, calm, active, second person ("you") — error docs empathetic.
- Every claim links to source line: ``[`src/index.js:24`](src/index.js#L24)``
- Frontmatter per file: `title`, `description`, `quadrant`, `version`, `status`, `lastUpdated`, `audience` (see `docs/README.md` for template).

---

## 8. Verification Checklist (Sofia Sign-Off)

- [ ] `node src/index.js --help` shows help, exit 0, no `ReferenceError`
- [ ] `node src/index.js --version` shows `1.0.0`, exit 0
- [ ] `node src/index.js` (no file) → `Error: Please provide --file` friendly, exit 1, no `chalk is not defined`
- [ ] `node src/index.js --file not-exist.js` → `ENOENT` human, exit 2, no stack
- [ ] `node src/index.js --file bad.js` (`var a =`) → `Parse error at 1:7`, exit 1, no `SyntaxError` stack
- [ ] `NO_COLOR=1 node src/index.js --file target/error.js > out.txt` → `out.txt` contains no ANSI escapes
- [ ] `FORCE_COLOR=1` overrides
- [ ] Terminal `chalk.gray` location readable on light + dark (contrast check)
- [ ] `error.linted.js` not written unless `--fix` (H0) → `Code fixed ...` not printed unless actually fixed

---

*Source: Sofia UX heuristic audit (discoverability 1/10 ... trust 2/10), live CLI repro: `ReferenceError: chalk is not defined` on error path, target/error.js 7 errors → false "fixed" UX, WCAG 1.4.1/1.4.3.*
