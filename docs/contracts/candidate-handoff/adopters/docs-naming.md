# docs-naming

| Skill | Status |
|---|---|
| `/docs-naming:audit-file-names` | Direct emission via `--json` on `skills/audit-file-names/scripts/inventory.sh` (dimensions `file-name-rule` for an `OFFENDER` row and `file-name-collision` for a `COLLISION` row, in the TSV's order); it accepts `--repo` (an alias of `--root`), `--json`, and `--unattended`, emits Rung 3 candidates at that step's highest confidence with size hint `S`, gates `file-name-collision` (`human_gated: true`), and fails open into `gaps[]` when the read root is not a git repository, a prerequisite is missing, the configuration cannot be read or names an unimplemented rule, or the roots track no file (`root-empty`). Without `--json` it prints the TSV rows unchanged |
