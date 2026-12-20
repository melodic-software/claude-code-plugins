---
bump: minor
---

### Added

- Add `--repo <dir>`, `--json`, and `--unattended` (`candidate-handoff/v1`) support to `audit-permission-state/scripts/audit.sh` and document them in `SKILL.md`.
- Cut `audit-instructions` sweep cost and make Phase D subagent-safe: add `slice-catalog.py` (per-lane surface/model slicing and verifier check slicing), `lane-runs.sh verify-marker` / `verify-check` staleness detection, `reconcile-report.py` (scripted row counts and dropped-row detection), and main-session stdin persistence via `persist-report.sh --report -`.
- Add read-only Stage 1 instruction and check inventory (`instruction-inventory.py`), deterministic-promotion mode (`--promote-deterministic`, `reference/deterministic-promotion.md`, `ai-deterministic-promotion` eval), and register `harness-config` in `docs/contracts/candidate-handoff/adopters/harness-config.md`.
