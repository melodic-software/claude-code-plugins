---
bump: patch
---

### Changed

- Retire `_lane_sender`, the dead `pr-merge.yml` lane-record and post-merge anchor carry paths (`babysit_postmerge_ctx_lane.py`, `babysit_postmerge_anchor.py`, `--lane-alerted`), and their tests (`--settle-from` now posts markers directly from `report["settle"]` without the retired anchor filter), and update `guard-contract.md`, `merge-readiness.sh`, `pull-request/reference/create.md`, and `babysit-prs` references away from retired `pr-merge.yml` and `enable-auto-merge.mjs`.
