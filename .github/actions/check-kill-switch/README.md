# check-kill-switch

Gates a CI lane on the org and repository kill switches, optional `GITHUB_TOKEN` budget/projection
checks, and optional `.github/automation-lanes.json` lane-block rules before its model step. See
[`action.yml`](action.yml) for inputs/outputs and [`budget-policy.mjs`](budget-policy.mjs),
[`projection.mjs`](projection.mjs), [`lane-gate.mjs`](lane-gate.mjs),
[`stop-record.mjs`](stop-record.mjs), [`check-kill-switch.test.mjs`](check-kill-switch.test.mjs),
and [`lane-gate.test.mjs`](lane-gate.test.mjs) for implementation and workflow classification.

## Rationale and constraints

- **Separate repo switch variable:** the repository switch uses its own name because a repo variable
  named `AUTOMATION_LANES_ENABLED` shadows the org variable in `vars` and could re-enable lanes
  under an org-wide stop. This gate cannot detect such a shadow; the token broker refuses write-lane
  mints while one exists.
- **No retry on `GET /rate_limit`:** GitHub counts `GET /rate_limit` against the secondary rate
  limit rather than the primary one, so the gate reads it once with no retry on failure, skips it
  when a switch already stops, and reads once more only after a `wait-seconds` sleep past the reset.
- **Rate-limit calibration basis (`rate-limits.json` pinned via [shared-files.json](../../../shared-files.json)):**
  - `start-run-minutes` (`21`): p90 of 25 successful issue runs from check-broker start to run end,
    rounded up.
  - `defer-run-minutes-pr-merge` (`6`): p90 of 29 first-attempt pr-merge arm runs (327 s, measured
    2026-11-20).
  - `defer-run-minutes-review` (`8`): under the 10.4 min p90 of 418 hosted review runs (2026-11-21);
    replayed over the 48 busiest windows (2026-11-22 to 2026-11-24), 8 min is the shortest horizon
    leaving every non-floor window at least one review's calls above `stop-floor` (130 left at
    tightest; 7 min leaves 102).
  - `defer-run-minutes` (`15`, `defer-project` `0.3`): on the mean burn curve of 16 exhausted
    windows (2026-11-18 to 2026-11-20, median exhaustion minute 50), deferral begins around minute
    23 while the mean curve of 17 non-exhausted windows never triggers it.
- **Start vs. switch gates:** set `budget: "true"` only on a workflow's first gate that begins new
  work so low budgets never discard work already in flight.
- **Stop records:** readers parse machine-readable `stop-record` annotations through `readStop` /
  `deferResets` in [`stop-record.mjs`](stop-record.mjs) (which retain legacy `cause=defer
  reset=<epoch>` compatibility), never human-facing notice prose.

## Job contract

A lane job using this gate must:

- Set read-only `permissions: contents: read, pull-requests: read`. `claude-code-action` passes
  `GITHUB_TOKEN` into the model's environment, so model jobs hold no App token or write credential
  ([ci-workflows ADR 0001](https://github.com/melodic-software/ci-workflows/blob/main/docs/adr/0001-keep-write-tokens-and-pull-request-settings-away-from-agents.md);
  enforced by [`model-job-permissions.test.mjs`](../../scripts/lib/model-job-permissions.test.mjs)).
- Run this gate and
  [`check-trusted-trigger`](https://github.com/melodic-software/ci-workflows/blob/main/.github/actions/check-trusted-trigger/action.yml)
  without `continue-on-error`.
- Guard the model step with:

  ```yaml
  if: steps.kill.outputs.proceed == 'true' && steps.gate.outputs.proceed == 'true'
  ```

  so a failed gate step leaving `proceed` empty stops the lane.
- Mint the App token only in a separate write job with no model, started only after both gates
  proceed.
