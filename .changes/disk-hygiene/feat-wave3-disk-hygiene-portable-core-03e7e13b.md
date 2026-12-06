---
bump: minor
---

### Added

- Add harness-agnostic command-safety evaluation core (`skills/clean/scripts/destructive_guard_core.py`, `lib/guard_shell_rules.py`, and `lib/guard_powershell_rules.py`) with a portable CLI (`--command` / `--command-stdin`, `--cwd`, `--mode`, `--tool`, `--authorized-data-root`, `--disabled`) returning structured JSON verdicts (`allow`, `ask`, `deny`) with zero Claude Code hook-envelope coupling.

### Changed

- Refactor `skills/clean/scripts/destructive_guard.py` into a thin Claude Code `PreToolUse` adapter delegating command-safety evaluation to `destructive_guard_core.py` while preserving existing hook envelopes, exit-code semantics, watchdog behavior, and module imports.
