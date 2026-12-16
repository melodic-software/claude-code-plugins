---
bump: patch
---

### Changed

- Retire `_lane_sender`, the dead `pr-merge.yml` lane-record and post-merge anchor carry paths (`babysit_postmerge_ctx_lane.py`, `babysit_postmerge_anchor.py`, `--lane-alerted`), and their tests (`--settle-from` now re-verifies each listed merge against live GitHub state before posting settled markers), and update `guard-contract.md`, `merge-readiness.sh`, `pull-request/reference/create.md`, and `babysit-prs` references away from retired `pr-merge.yml` and `enable-auto-merge.mjs`.
