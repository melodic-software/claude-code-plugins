---
bump: minor
---

### Added

- `/work-items:measure-delivery --pr-cycle-time` (`pr-cycle-time.mjs`): opt-in weekly/monthly median and p90 PR open-to-merged (and ready-to-merge within budget) cycle-time trend routed through `lib/gh-run.mjs` with bounded `CALL_BUDGET`, adaptive date-slice splitting, offline `--snapshot` support, and paired revert PR counter-metrics.
- `--unattended` and `--json` / `--handoff-json` (`candidate-handoff/v1`) output on `delivery-metrics.sh` and `pr-cycle-time.mjs`, emitting Rung 2 delivery/PR-cycle-time degradation candidates paired with rework/revert counter-metrics and failing open into `gaps[]` on missing prerequisites, missing forge access, or rate limits.
- `squash_same_timestamp_share` and `lead_time_caveat` metadata in `delivery-metrics.sh` flagging when squash landings collapse author and committer timestamps (`at == ct`).

### Fixed

- Replaced O(N^2) revert-target and subject scans in `delivery-metrics.sh` with O(N) indexing and revert-filtered body reads, reducing an 84-day ~10,000-commit run from >25s to under 3s while preserving totals and trend counts.
- `merge-risk-failures.mjs` now adaptively splits date slices approaching the 1,000-PR search cap instead of truncating 7-day windows, and resolves `pr-pipeline.yaml` through the repository's convention home (`lib/resolve-convention-home.sh`).
