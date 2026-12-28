---
bump: minor
---

### Changed

- Default `judge_samples` and `accuracy.nomination_passes` to `1` for report-only rows under `standard`/`light` verification (preserving the mandatory floor of `3` for fix-eligible edits and relay-eligible `restated-fact` panels, and opting up to `3` / `2` under `strict`), with `verification: off` skipping judges.
