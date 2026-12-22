---
bump: minor
---

### Changed

- **The agent brief-check hook is off by default.** `agent_brief_check_enabled` now defaults to `false`, so no agent spawn gets the keyword note unless you or the repository turn it on. When it is on, it skips forks, which inherit the conversation.
- **`find-handoff` reads transcripts through a script.** `scripts/scan_candidates.py` lists the lost-handoff candidates in recent transcripts, with each one's path resolution, background delivery state, prompt regions and older `/loop` re-arm entries, redacted. The skill now chooses among them and confirms, in place of parsing transcripts by hand, and `reference/rung-3-marker-detection.md` is gone.

### Added

- **`scripts/resolve-setting.mjs` resolves a session-flow setting** from the repository file, the user option and the default, and prints the value, the layer that supplied it and any invalid layer it dropped.
