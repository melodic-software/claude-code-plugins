# Limits: API pacing, start gates, and deferral

- **Pacing (`pace`, `pace-pr-merge`):** `pace` (`github-token`, default `0.2`) is the share of the
  header's limit projected left at reset under which a timer-driven lane skips a scheduled tick when
  the previous scheduled run marked a clean pass (`Mark this tick's work done`), so two ticks in a
  row are never both skipped and cadence halves (`.github/actions/log-api-budget/pace.mjs`, read by
  the lost-run reconciler, `pr-unblock-dispatch`, `work-unblock` sweep, and `pr-merge`
  `dispatch-post-merge-runs`); `0` turns pacing off. `pace-pr-merge` (`github-token`, `0.3`,
  `rate-limits.json` alone) replaces `pace` for `pr-merge`.
- **Start gate (`start-gate`, `start-project`, `start-run-minutes`):** `start-gate` (`github-token`,
  `0.1`) stops a work-starting kill-switch gate (`.github/actions/check-kill-switch`, `budget:
  "true"`) when remaining is under the floor while reset is ahead (or on 403, 429, `retry-after`, or
  0 remaining; set in `rate-limits.json` alone). On `work-resolve-issue`'s first call
  (`project: "true"`), `.github/actions/check-kill-switch/projection.mjs` also stops with cause
  `budget` when projecting burn to `start-run-minutes` (`21`) leaves under `start-project` (`0.3`,
  scaled to reset if sooner); `work-unblock`'s sweep re-fires that stop after reset.
- **Deferral (`defer-project`, `defer-run-minutes`):** `defer-project` (`0.3`, `0` disables) and
  `defer-run-minutes` (`15`) defer first-attempt runs on `pr-merge` (`defer-job: pr-merge`,
  `defer-run-minutes-pr-merge: 6`) and hosted review callers (`defer-job: review`,
  `defer-run-minutes-review: 8`) when projected remaining falls below `defer-project` (`CI Status`
  and `pr-dispatch-feedback` never defer; re-runs never defer).
- **Sweep hold (`sweep-hold`, `sweep-hold-minutes`):** `sweep-hold` (`0.2`) and
  `sweep-hold-minutes` (`15`, `rate-limits.json` alone) pause `pr-dispatch-feedback`'s scheduled
  sweep (`feedback-dispatch.mjs`, `lateWindowHold`) near reset without recording rounds or recovery.
  Remaining thresholds in `limits.api` feed the hub sampler; `resolve-config` passes the block
  through as set.
