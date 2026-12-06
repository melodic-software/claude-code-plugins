---
bump: minor
---

### Added

- Extract the harness-agnostic portable Node command-safety engine (`core/dangerous-git-policy.mjs` and `core/shell-parse.mjs`) with a standalone CLI returning structured JSON decisions, plus a thin `k = 1` Claude Code `PreToolUse` Node adapter (`hooks/block-dangerous-git.mjs`) verified byte-for-byte equivalent against `hooks/block-dangerous-git.sh`.
