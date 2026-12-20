---
bump: minor
---

### Added

- Added optional `--effort <level>` (`low|medium|high|xhigh|max`) passthrough and resolved `effort` / `cli_version` metadata recording to `evals/sources/harness/run-cell.sh` (`meta.json`) and `evals/sources/judge/judge.py` (`labels.jsonl`, calibration, and score rows) without changing default behavior when `--effort` is omitted.
