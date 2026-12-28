---
bump: minor
---

### Changed

- Default `observer_step_check` to `false` (configurable opt-in) to avoid automatic mid-turn conversation forks when `observer_enabled` is turned on; document that live checks require enabling a trigger option and that interactive sessions without live checks fall through to billed catch-up analysis (`observer_analysis_enabled`).
- Inject elapsed and remaining time against `report_by` into `scripts/away.py` `Stop` and `UserPromptSubmit` hook messages.
- Prune `[ ]` reply self-checklists in `running-retro`, `continue-in-background`, and `handoff` in favor of deterministic `save_point.py` / ledger verification.
