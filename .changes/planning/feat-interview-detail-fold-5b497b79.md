---
bump: minor
---

### Changed

- `/planning:interview`: one setting, `question_detail`, now decides how a round prints: `full`, `standard` or `lightning`. The `interview_style` userConfig option is removed; set `question_detail: lightning` instead. `interview_style: lightning` in `docs/conventions/planning.yaml` and the `minimal` value are read as `lightning`, so a `minimal` setting now also gets lightning's round cap of 8 and its whole round in one message. `round.sh show` and `measures` no longer take `--level minimal`.
