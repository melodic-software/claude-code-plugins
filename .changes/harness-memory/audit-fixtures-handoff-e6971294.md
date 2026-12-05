---
bump: minor
---

### Added

- `audit-spine.sh` and `nested-agents-check.sh` take `--repo <dir>`, `--json` and `--unattended`; `--json` prints a `candidate-handoff/v1` envelope of the N1, RD1 and M2 findings, and a check that cannot run becomes a `gaps[]` entry. `--root` stays as an alias of `--repo`.

### Changed

- `audit-spine.sh` runs each spine check once per pass and takes its header counts from that run's findings.

### Fixed

- N1 (`nested-agents-check.sh`) skips `AGENTS.md` files under `fixtures`, `__fixtures__`, `evals` and `testdata` directories, which hold test data, not instruction files.
