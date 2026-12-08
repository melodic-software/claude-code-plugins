---
bump: patch
---

### Fixed

- `/session-flow:setup check` reports the `away_orchestrate` setting, setup's prerequisites name `gh` for `/session-flow:tidy-work`, its repository-settings note points at the settings table, and the workflow checklist and review handoff follow the Task kinds table and the verification level.
- Handoff, find-handoff, reanchor and the save-point references now cover the default shape-5 handoff and describe the current in-region `/loop` re-arm, and clean-stop opens pull requests through `/source-control:pull-request create --unattended` when that skill is enabled.
- The handoff structure reference no longer claims a complete list of `new` refusals: it gives examples, and says a missing or unreadable predecessor with a handoff file name is a broken link, not a refusal.
