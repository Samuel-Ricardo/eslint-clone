# ADR Index — eslint-clone

| ADR | Title | Status | Date | Impact |
|-----|-------|--------|------|--------|
| [ADR-001](ADR-001-parser-espree.md) | Parser: `espree` hard-coded | Accepted → Review | 2024-03-30 | Locks `raw`/`loc` shape, needs `comment:true` |
| [ADR-002](ADR-002-codegen-astring.md) | Codegen: `astring` | Accepted → Re-evaluate | 2024-03-30 | Lossy (comments, quotes), needs fixer model |
| [ADR-003](ADR-003-chalk-ux.md) | UX: `chalk` 5.3.0 | Accepted — Bug to fix | 2024-03-30 | Missing import B01, ESM-only |
| [ADR-004](ADR-004-state-map-vs-array.md) | Stores: `Map` vs `Array` | Accepted → Amend | 2024-03-30 | Map loses multi-errors, shadows |
| [ADR-005](ADR-005-traversal-visitor.md) | Traversal: hand-rolled DFS | Accepted → Revisit | 2024-03-30 | Bug B02, visits non-nodes, stack risk |
| [ADR-006](ADR-006-no-config-no-plugin.md) | Scope cut: no config/plugin | Accepted → Evolve | 2024-03-30 | God object, O/C violation |
| [ADR-007](ADR-007-esm-node-cli.md) | Runtime: ESM + `parseArgs` | Accepted | 2024-03-30 | Single-file, sync I/O, no shebang |

**Process:** MADR 4.x · All ADRs filed as `docs/adr/ADR-###-slug.md`. Review pending stakeholder sign-off per Wilson protocol **STOP**.

**Top 3 debts to resolve before rule #3:**

1. **B02** Hook casing — breaks core feature.
2. **B03** Quote fixer vs `astring` — inconsistency.
3. **ADR-006** Separate Linter/Fixer/Formatter seams.

See `../architecture.md` §13 for summary table and §14 roadmap.
