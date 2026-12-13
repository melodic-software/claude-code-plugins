---
bump: major
---

### Removed

- **The clean guard's `CLEAN_GUARD_ACK` acknowledgement prefix.** It no longer exists: the prefix grants nothing and the guard never returns an `ask` decision.

### Changed

- **The clean skill's destructive guard denies every destructive command during a clean run, attended or not.** The reason ends with the command for the user to run themselves: `! <command>` on the Bash tool, the command to run in PowerShell on the PowerShell tool. A command holding a control, bidi or invisible formatting character is not repeated; the reason says it cannot be shown safely. After the confirmation gate the skill hands the user the exact apply command to run with `!` instead of running it itself. The guard now also denies `git-branch-delete.sh --apply`, so branch deletion follows the same owner-run handoff.
