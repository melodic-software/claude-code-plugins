---
bump: minor
---

### Added

- `scripts/detect.sh` accepts `--repo <dir>` (an alias of `--root`), `--json`, which prints one `candidate-handoff/v1` envelope of `unscoped-rule`, `demote-section` and `promote-section` candidates instead of the TSV rows, and `--unattended`, which keeps the run strictly read-only with no prompt. A missing git, a read root outside git, a named path outside the read root or unreadable, and an empty corpus become `gaps[]` entries. Without `--json` the TSV output is unchanged.
