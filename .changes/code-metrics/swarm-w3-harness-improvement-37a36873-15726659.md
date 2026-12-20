---
bump: minor
---

### Added

- Add CI and IaC security-scanner inline suppression markers (`zizmor`, `checkov`, `trivy`, `tfsec`) to `suppression-scan.py`.
- Add read-only Stage 1 config-level exclusion scanner (`config-exclusion-scan.py`, `--include-configs`) and ship shared `reference/ecosystem-resolution.md`.
- Add `--repo <dir>` and `--unattended` (`candidate-handoff/v1`) support to `audit-suppressions.sh` and register `code-metrics` as a `candidate-handoff` adopter.
