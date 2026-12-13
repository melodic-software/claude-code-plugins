---
bump: major
---

### Changed

- **The destructive guard never asks; it denies and hands the owner the command.** The exact engine `apply` and `handoff-apply` calls, the PowerShell deletion spellings while a run is open, an engine-gate read-only supporting command that names the engine, and an engine-gate watchdog timeout now get `permissionDecision: "deny"` in every permission mode, where they used to get `ask`. Each reason keeps its explanation (the tier, count and every path for `apply` and `handoff-apply`) and ends with the command for the owner to run themselves: `! <command>` for Bash, the bare command for PowerShell. A command holding a control, bidi or invisible formatting character is not repeated; the reason says it cannot be shown safely. A removal approval no longer waits on a prompt nobody answers in an unattended session. `/disk-hygiene:clean` now shows the tier's paths and hands the owner the `!`-prefixed `apply` or `handoff-apply` command instead of running it.

### Removed

- The `ask` decision value: the portable `destructive_guard_core.py` CLI and the guard decision log report only `allow` or `deny` (plus the log's `none` and `not-run`).
