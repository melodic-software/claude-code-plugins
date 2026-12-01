---
bump: major
---

### Changed

- `/planning:interview`: one setting, `question_detail`, now decides how a round prints: `full`, `standard` or `lightning`. The `interview_style` userConfig option is removed; set `question_detail: lightning` instead. `minimal` reads as `lightning`, and so does `interview_style: lightning` in a `docs/conventions/planning.yaml` that sets no `question_detail`, so a `minimal` setting now also gets lightning's round cap of 8 and its whole round in one message. `round.sh show` and `measures` read `--level minimal` as `lightning`.
