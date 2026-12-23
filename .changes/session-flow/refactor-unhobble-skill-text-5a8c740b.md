---
bump: minor
---

### Changed

- **A handoff no longer reads and ticks a checklist.** The reply reports only the outcomes that apply: the `validate` verdict, the `wip_commit` result, why it is prompt-only, off-thread work left running and a withheld suggestion. `reference/full-path-checklist.md` and `reference/prompt-only-checklist.md` are gone.
- **A handoff reads a few named sections of the save-point guides**, not all of them. The slots in the new file already say what goes in each section.
- **`recall` condenses matching sessions itself**, and starts a subagent only for a session that needs several more scans.
