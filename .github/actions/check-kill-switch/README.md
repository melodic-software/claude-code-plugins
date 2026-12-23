# check-kill-switch

Gate a CI lane on the org and repository kill switches before its model step, and, on a gate that
starts new work, on the GITHUB_TOKEN budget too. The lane proceeds only when both switches read
exactly `true`; a switch that is unset, empty or holds any other value stops it
([isolation ladder](../../../plugins/autonomy/reference/guardrails/isolation-ladder.md#ci-lanes-on-provider-hosted-runners)
condition 4). Nothing writes the switches automatically: they are manual brakes.

With `budget: "true"` and both switches proceeding, the gate makes one GET /rate_limit with
`token` and reads the core pool from the `x-ratelimit-limit`, `-remaining` and `-reset` headers,
or from the body's `resources.core` when a header is missing. It stops the lane while remaining
is under github-token's `start-gate` share of the limit and the reset is still ahead. The share
is read from [`rate-limits.json`](../log-api-budget/rate-limits.json) alone (0.1); no
`pr-pipeline.yaml` field overrides it. A share of 0 turns the read off. A refused read (403, 429,
a `retry-after` header, or `x-ratelimit-remaining: 0`) stops the lane with cause `budget`, since
more calls would be refused too; its reset is `x-ratelimit-reset`, else now plus `retry-after`,
else now plus 60 seconds. A read that fails otherwise (a transport error, a timeout, a 5xx or a
401) or carries no reading, or a share that cannot be read, proceeds with a warning; the rate
guard's `stop-floor` is the backstop. GitHub counts GET /rate_limit against the secondary limit,
not the primary one, so the gate makes it once, with no retry, and not at all when a switch
already stops. Each read logs one
`start-gate` notice with the body's core block and the response's rate-limit headers, so the two
can be compared.

[`budget-policy.mjs`](budget-policy.mjs) makes every budget verdict and its notice line: this
gate's start and defer decisions and the pacer's. The gate and the pacer keep only the reads.

With `project: "true"` as well, the same reading also stops the
lane, with cause `budget` and the window's reset, while the pacer's projection
([`projection.mjs`](projection.mjs), the arithmetic
[`pace.mjs`](../log-api-budget/pace.mjs) uses) of the window's burn rate to github-token's
`start-run-minutes` from now leaves under `start-project` of the header's limit: a run started now
would end in a window with less than that share left. When the reset comes first, only the part of
the run before the reset draws on this window, so the projection to the reset is held against
`start-project` scaled by the seconds to the reset over the horizon's seconds.
Both values are read from `rate-limits.json` alone (`start-project` 0.3, `start-run-minutes` 21,
the p90 of 25 successful issue runs' check-broker start to run end, rounded up). `start-project`
is a share of the header's limit, like `pace`. The `start-gate` share is checked first and
still stops on its own. A reading that cannot project, or a value that cannot be read, proceeds
with a warning. The notice names the projected share, the horizon and the threshold.

With `defer: "true"`, on a gate whose work a later run recovers, the same one read defers the job
(proceed `false`, cause `defer`, the window's reset) while the projection of the window's burn rate
to the job's horizon leaves under github-token's `defer-project` share of the header's limit. When
the reset comes before the horizon, only the part of the job before the reset draws on this window,
so it defers while the projection to the reset leaves under `defer-project` x seconds to the reset
/ horizon seconds. The horizon, the job's measured run time (its p90 except
for review, below), is the gate's `defer-minutes` when set, else github-token's `defer-run-minutes-<defer-job>`, else
`defer-run-minutes`. `defer-run-minutes-pr-merge` is 6: the p90 of the 29 first-attempt pr-merge
arm runs listed on 2026-11-20 is 327 s. `defer-run-minutes-review` is 8, for both hosted review
callers' gates, under their p90 of 10.4 minutes (418 hosted review runs of 2 minutes or more, listed
on 2026-11-21): replayed over the 48 busiest windows of 2026-11-22 to 2026-11-24, 8 is the shortest
horizon that leaves every window not already at `stop-floor` at least one review's calls above it
(130 left at the tightest; 7 leaves 102). The github-token values are read from `resolved-config`'s `limits.api` (`pr-pipeline.yaml`) over `rate-limits.json`
(`defer-project` 0.3, `defer-run-minutes` 15: on the mean burn curve of the 16 windows that ran
out between 2026-11-18 and 2026-11-20, at a median of minute 50, those values start deferring at
about minute 23, and the mean curve of the 17 windows that did not run out never reaches them). `defer-project` 0
turns deferral off. The defer path reads no `start-gate` floor and never waits; a run attempt over
1 never defers, so the run that recovers deferred work always does it. A refused read defers, as it
stops a start gate. Each deferral logs a `defer` notice naming the cause, the projected share and
the reset, as an epoch second and in UTC.

A start nothing re-fires sets `wait-seconds`: a budget stop whose
reset is within it sleeps to a second past the reset and reads the budget once more, deciding
again on that reading. It logs `started after the reset` when the start then goes ahead. The value
follows rate-guard's `waitBudgetMs` rule, and the job's timeout must hold it.

With `lane` set, the gate also reads that lane's `lanes.<id>` block in
[`.github/automation-lanes.json`](../../automation-lanes.json) in
[`lane-gate.mjs`](lane-gate.mjs). It reads the block only after both switches proceed, so the block
can stop a lane but never start one a switch, or a per-lane variable such as
`PR_REVIEW_DISABLED`, turned off. It stops the lane with:

- `lane-off` when `enabled` is `false`, before the budget read and any other read, or when the
  block cannot be read: no `lanes.<id>` section, a config the schema rejects, or a `max-open` with
  no `open-label`. A block the lane cannot read stops it as a switch it cannot read does
  ([isolation ladder](../../../plugins/autonomy/reference/guardrails/isolation-ladder.md#ci-lanes-on-provider-hosted-runners)
  condition 4).
- `at-cap` when the open issues carrying `open-label` reach `max-open`, after the budget read;
  `open-kind: all` counts open pull requests carrying it too. A `max-open` of 0 stops before any
  read, an unset one is no cap, and a count that fails stops the lane.
- `not-due` when the gate passes `done-job` and fewer than `every-days` calendar days passed since
  the newest completed main run of `<lane>.yml` whose `done-job` job succeeded (read back through
  the newest 400 runs). A read that fails stops the lane. A gate with no `done-job` has no cadence.

A gate that passes `done-job` and sets the `FAILED_HEAD_SHA` environment variable to a commit
also stops `not-due` while an unexpired `<lane>-failed-<sha>` artifact from a main run of the
same repository exists for that commit, so a scheduled run skips a head its lane already failed on
until main advances. A checkpoint that cannot be read proceeds with a warning. The architecture
scan and the mutation lane set it to `github.sha` on a schedule and to empty otherwise, and upload
that artifact, kept 30 days, when their run fails.

`force: "true"` on a `workflow_dispatch` run skips `lane-off` and `not-due`, never the switches,
the budget or `at-cap`. The gate then also writes `enabled`, `every-days`, `max-open`, `open` and
`last-run` for a later step, such as the architecture scan's own `no-merges` check. Each lane stop
logs a `lane-gate` notice naming its cause. The gates that pass `lane` today are the first gates of
`measure-skill-edit` (`check-inputs`), `on-scan-architecture` (`gate`, with
`done-job: Scan`), `on-tidy-code` (`select-areas`), `on-mutation-tests`
(`check-range`, with `done-job: Audit Complete`), `upstream-apply-changelog` (`select-release`) and
`pr-run-plugin-evals` (`compare-prepare`), and the eval leg's `run-eval` gate, which reads the block
its caller names in `lane-block` (`pr-run-plugin-evals` on both of the evals workflow's leg calls).
[`lane-gate.test.mjs`](lane-gate.test.mjs) lists those gates, fails on a lane that has a workflow
here but neither a gate that reads its block nor a recorded reason (today only `pr-require-checks`,
whose CI Status is a required check that no gate may stop), and checks a pull-request, a scheduled
and an issue lane. A sparse job that reads a block lists `.github/automation-lanes.json`,
`.github/scripts/lib/lane-config.mjs` and `.github/scripts/lib/github-client.mjs`, and, when it
passes `done-job` or its block sets `max-open`, `.github/scripts/lib/github-rest.mjs` and
`.github/actions/log-api-budget/rate-guard.mjs` too.

The repository switch has its own name because a repository variable named
`AUTOMATION_LANES_ENABLED` replaces the org value in `vars`, so it could re-enable lanes under an
org-wide stop. This gate cannot see such a shadow. The token broker refuses a write lane's mint
while one exists.

## Inputs

[`action.yml`](action.yml) declares each input with its default and description.

Set `budget: "true"` only on a workflow's first gate on a schedule or event that begins a run's
work. Today those are `maintenance-delete-stale-branches` (`select-stale-branches`),
`maintenance-file-recurring-issues`, `measure-skill-edit` (`check-inputs`),
`on-scan-architecture` (`gate`), `on-tidy-code` (`select-areas`),
`on-mutation-tests` (`check-range`) and `upstream-apply-changelog` (`select-release`). Every
other gate reads the switches, and its lane block where it passes `lane`, only, so a low budget
never throws away work already under way: the model legs, the writes, pushes and publishes after a
model turn (including the gate inside `setup-maintenance-write`), the architecture scan's find
leg and filing, the red-main demotion jobs, the branch deletion after its selection, and the plugin
evals, which a person or a pull request starts.

No workflow passes `project`, `defer` or `wait-seconds` today; the inputs stay for a gate that
needs them. A budget stop ends the run neutral: a notice, no failed step. A job that sets
`budget: "true"` or `defer: "true"` checks out fully or lists `.github/actions/log-api-budget/` in
its sparse checkout, where the values are read.

[`check-kill-switch.test.mjs`](check-kill-switch.test.mjs) classifies every gate in
`.github/workflows`, including the one `setup-maintenance-write` runs, as a start or a switch gate
and fails on one it does not know, on a start gate without `budget: "true"`, on a switch gate that
reads the budget or defers, on any gate that passes `wait-seconds`, and on a step that runs after a
budget stop and fails the job or writes `::error`. Its `admission`, `first-call` and `defer` kinds
check the shapes of the `project` and `defer` inputs, and no gate uses them today.

## Outputs

[`action.yml`](action.yml) declares each output and its description.

The step always exits 0. A stopped lane is an expected outcome, not a failure. A lane reports its
stop through `stop-notice` rather than a step of its own. `{why}` reads "the GITHUB_TOKEN budget is
low until `<reset>` (epoch seconds), which stops" on a budget stop, "the lane's lanes block stops" on
`lane-off`, `at-cap` or `not-due`, and "the lanes kill switch stops" otherwise, so neither a budget
nor a block stop is read as a switch. Every start gate except
`measure-skill-edit`'s `check-inputs` passes `stop-notice`, as do the branch deletion
and the red-main report gate in `file-demotion-issues`; the other gates write no notice
and skip the steps their `proceed` guards. Four switch-only gates keep their own
`Stop when the kill switch is on` step, which writes `::error` and fails the job on a switch or
lane-block stop: `pr-run-plugin-evals`'s `compare-prepare` and `compare-record`, the eval leg's
`run-eval`, and `measure-skill-edit`'s `generate-edit`.

Every stop also logs one stop record, a notice whose title is `stop-record` and whose message is
JSON: `{"pool":"core","cause":"defer","reset":1800000000}` for a budget or defer stop,
`{"pool":null,"cause":"switch","reset":null}` for a switch. A reader takes the stop from the job's
check-run annotations through `readStop` or `deferResets` in [`stop-record.mjs`](stop-record.mjs),
never from the notice text, which is for people. Those readers also accept the older
`cause=defer reset=<epoch>` text, so runs from before the record still read.

## Job contract

A lane job that uses this gate:

- Sets `permissions: contents: read, pull-requests: read`, both read-only. claude-code-action
  passes the job's `GITHUB_TOKEN` into the model's environment, so a job that runs a model holds
  no App token or other write credential
  ([the ci-workflows record](https://github.com/melodic-software/ci-workflows/blob/main/docs/adr/0001-keep-write-tokens-and-pull-request-settings-away-from-agents.md);
  [`model-job-permissions.test.mjs`](../../scripts/lib/model-job-permissions.test.mjs) fails one
  that does). Every write runs in a separate job with no model, under the lane's App token.
- Runs this gate and [`check-trusted-trigger`](https://github.com/melodic-software/ci-workflows/blob/main/.github/actions/check-trusted-trigger/action.yml) with no
  `continue-on-error`.
- Gives the model step this condition:

  ```yaml
  if: steps.kill.outputs.proceed == 'true' && steps.gate.outputs.proceed == 'true'
  ```

  A gate step that errors or writes no output leaves `proceed` empty, which also stops the lane.
- Mints the App token only in the separate write job, which runs no model and starts only after both gates proceed, so a stopped lane never holds one.

## Tests

`npm test` in this directory runs `node --test`; `scripts/run-outside-node-suites.sh` runs it in CI.
