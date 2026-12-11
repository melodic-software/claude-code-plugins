---
bump: patch
---

### Changed

- The clean skill's destructive guard no longer lets a `CLEAN_GUARD_ACK=1` (or PowerShell `$env:CLEAN_GUARD_ACK=1;`) prefix run a destructive command on the model's word alone. It now returns a PreToolUse `ask` decision, so Claude Code shows the user the exact command to approve, and a non-interactive session fails closed. Unacknowledged destructive commands are still blocked, and safe commands are still allowed with no prompt.
