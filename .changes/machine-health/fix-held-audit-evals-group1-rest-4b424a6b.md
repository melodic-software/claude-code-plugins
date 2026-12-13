---
bump: patch
---

### Fixed

- **`audit`: the removal and demotion proposals read their streaks from reports.** `SKILL.md`,
  `reference/shared/discovery-guide.md`, `reference/windows/check-catalog.md` and the catalog schema
  said each crash increments `crash_count` and that `identical_streak` counts identical outputs, but
  no script updates either field, so a check that kept crashing never reached the removal proposal.
  They now say to read 3 consecutive crashes from the last reports under `<OutputBase>/reports/`,
  and 4 identical outputs from `state/history.jsonl` and the last reports. The thresholds are
  unchanged and both fields stay required.
