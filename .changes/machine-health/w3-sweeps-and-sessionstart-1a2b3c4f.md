---
bump: minor
---

### Fixed

- `audit`: rescope the `--scheduled` write claim in `skills/audit/SKILL.md` to the session's own Write-tool writes while acknowledging orchestrator outputs and `/discovery:research` artifacts (#21608).
- `setup`: restore the structural `scheduled-settings.json` `permissions.deny` boundary in `Install-MonthlyRun.ps1`, `monthly-run.ps1` (`--settings` / `--with`), and Desktop task docs in `schedule.md` to block custom check script writes, catalog overlay writes, approval/mute edits, and elevated-pass commands during unattended scheduled runs (#21608).
