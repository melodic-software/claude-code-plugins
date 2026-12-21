# Start pr-unblock from a push-to-main dispatcher checked at the gate and the broker

- Status: accepted
- Date: 2026-10-12
- Amends: [ADR 0058](0058-mint-lane-app-tokens-through-an-oidc-broker.md), point 3: the broker's
  trusted-actor check gains the dispatcher path below
- Superseded in part by `.github/workflows/pr-run-activity-write.yml`, which runs no skill, and no
  workflow sets `allowed_bots`: Decision 5.
- Superseded in part by [#22464](https://github.com/melodic-software/claude-code-plugins/pull/22464):
  check-trusted-trigger no longer has the `dispatcher-run-id` gate of Decision 3 or the inputs
  that configured it, since no workflow passed them.
- Superseded in part by `.github/workflows/on-pull-request-unblock.yml`: the dispatcher of
  Decision 1. `pr-unblock-dispatch.yml` and its `pr-unblock-<activity>.yml` lanes are gone, and the
  lane starts on `workflow_run` or a `workflow_dispatch` on `main`.
- Superseded in part by `melodic-software/azure-iac`: the broker check of Decision 4. The broker
  accepts only `lane`, `activity`, `pr_number` and `release` in a request and refuses any other
  field, `dispatcher_run_id` included
  ([azure-iac `authorize.mjs`:20-34](https://github.com/melodic-software/azure-iac/blob/9d90384bf30d68a271bc37975132355ec7c0291d/src/lanes-token-broker/src/authorize.mjs#L20-L34)).

## Context

"Workflows will not run on `pull_request` activity if the pull request has a merge conflict"
([Events that trigger workflows](https://docs.github.com/en/actions/reference/workflows-and-actions/events-that-trigger-workflows),
fetched 2026-10-12), so the PRs pr-unblock exists for never start a PR-event lane. A workflow must
start it from outside the PR. An event raised with `GITHUB_TOKEN` creates no run except
`workflow_dispatch`, `repository_dispatch` and `pull_request` runs that need approval (same
page), so the lane is started by `workflow_dispatch`. A sandbox probe showed that a run dispatched with
`GITHUB_TOKEN` names only `github-actions[bot]` (id 41898282) as sender, actor, triggering actor
and OIDC actor, and nothing in it names the dispatching run (pr-pipeline-sandbox runs 38155572048
and 38155580529). The trigger gate and the broker trust only listed actors
([ADR 0049](0049-run-ci-lanes-on-github-hosted-runners-under-trigger-and-token-hardening.md)
condition 1, ADR 0058 point 3), and on its own a `github-actions[bot]` sender cannot be told apart
from any workflow in the repository holding `actions: write`.

## Decision

1. **A scripted dispatcher.**
   `pr-unblock-dispatch.yml` runs on a push to
   `main`, on a half-hourly schedule five minutes after the lost-run reconciler's :04 and :34
   ticks, and on a listed human's `workflow_dispatch`, only on `refs/heads/main`, with no model
   and no App token:
   its `GITHUB_TOKEN` holds `actions: write` and three reads. It checks the kill switch, checks a
   hand run or any re-run with `check-trusted-trigger` (`require-pr: false`,
   `require-kind: human`; that mode handles no `schedule` event, so a scheduled run's re-run stops
   and the next tick replaces it), then runs
   `.github/scripts/pr-unblock/dispatch.mjs`: open, non-draft,
   same-repository PRs into `main` that GitHub reports `CONFLICTING`, re-querying `UNKNOWN` up to 5
   times 10 s apart, skipping a PR whose head already has a `pr-unblock-resolve-conflicts / resolve-conflicts` check
   from the GitHub Actions app, and dispatching `pr-unblock-resolve-conflicts.yml` for at most 3 per run with
   `pr-number` and `dispatcher-run-id`. It filters no labels or authors; the lane decides those
   once, from its own config and gate. Basis:
   `pr-unblock-dispatch.yml`, its triggers and
   job `dispatch`; `.github/scripts/pr-unblock/dispatch.mjs`, `DEFAULTS`,
   `listAll` and `dispatchConflicting`. The retry count and delay and the cap of 3 (`DEFAULTS`) are judgment.
2. **The lane runs on `workflow_dispatch` only**, from the dispatcher or a listed human. Basis:
   `pr-unblock-resolve-conflicts.yml`.
3. **The gate checks the dispatcher run.** A `workflow_dispatch` sent by `github-actions[bot]`
   proceeds only when the `dispatcher-run-id` it carries names a run of the dispatcher on the
   default branch, started by a push, a schedule or a listed human, with a listed human on any
   re-run attempt,
   its head an ancestor of the tip and no tag named like the branch, and this run is
   the dispatched lane's `pr-unblock-<activity>.yml` created inside the dispatcher run's window: from its `run_started_at` to the
   earlier of its `updated_at` and ten minutes later. The PR author check still applies. Basis:
   [`rerun-verification.mjs` before #22464](https://github.com/melodic-software/claude-code-plugins/blob/56b5abd9c7f467507ae1681360bf9cef04094fc2/.github/actions/check-trusted-trigger/rerun-verification.mjs);
   [README](https://github.com/melodic-software/claude-code-plugins/blob/bc6c730e31f/.github/actions/check-trusted-trigger/README.md). The ten-minute cap is
   judgment ([`WINDOW_MS`](https://github.com/melodic-software/claude-code-plugins/blob/56b5abd9c7f467507ae1681360bf9cef04094fc2/.github/actions/check-trusted-trigger/rerun-verification.mjs#L7), before [#22464](https://github.com/melodic-software/claude-code-plugins/pull/22464)).
4. **The broker repeats the check.** The request carries `dispatcher_run_id`; when the OIDC actor
   is `github-actions[bot]`, the broker mints only after the same dispatcher checks, a
   byte-equal check of the dispatcher file against the tip (`workflow-modified`), and one read of
   the dispatcher run's record of the runs it dispatched. Basis:
   [pr-run-activity.md, "The lane token broker"](https://github.com/melodic-software/claude-code-plugins/blob/e2cc5dacdc81aab3bd786992a91aaab9140bb78b/docs/conventions/pr-pipeline/pr-run-activity.md#the-lane-token-broker);
   `melodic-software/azure-iac` `src/lanes-token-broker/src/dispatcher.mjs:40-77`.
5. **The skill step admits the bot only then.** claude-code-action gets
   `allowed_bots: github-actions` only when `dispatcher-run-id` is set. Basis:
   `pr-run-activity-write.yml:546-549`.

## Alternatives considered

- **The broker trusts `github-actions[bot]` on the pr-unblock caller with no run check.**
  Rejected: the broker, the independent check, could not tell the dispatcher from any workflow
  holding `actions: write`, including one on a same-repository PR branch. Basis: the sandbox
  probe runs in Context; the owner confirmed the run-id check at the broker on 2026-10-11.
- **A separate dispatch App.** Rejected: a second App, key and trusted-list row for one call.
  Basis: judgment, under the same owner confirmation.
- **Require the dispatcher run to still be running.** Replaced by the window: a dispatched run
  that waited in the per-PR queue would fail it, while the window still binds the dispatched run
  to one dispatcher run. Basis: `pr-unblock-resolve-conflicts.yml` (each job's `queue: max`); check-trusted-trigger
  README, window paragraph.
- **The reconciler dispatches the dispatcher, or the dispatcher starts on `workflow_run`.**
  Rejected for the schedule in point 1: either sends a dispatcher run the gate and the broker
  refuse (a `github-actions[bot]` `workflow_dispatch`, or a `workflow_run` dispatcher with no
  review upstream), so both would need a new trust path. A schedule they already accept. Basis:
  [`rerun-verification.mjs` before #22464](https://github.com/melodic-software/claude-code-plugins/blob/56b5abd9c7f467507ae1681360bf9cef04094fc2/.github/actions/check-trusted-trigger/rerun-verification.mjs); `melodic-software/azure-iac`
  `src/lanes-token-broker/src/dispatcher.mjs:32,141`; owner decision on #9496.

## Consequences

- Any workflow on any branch of this repository could get a `GITHUB_TOKEN` with `actions: write`
  and dispatch a `pr-unblock-<activity>.yml` lane on `main` naming a real dispatcher run inside its window. Run-id
  membership refused that dispatch: the dispatcher uploaded a `pr-unblock-dispatched-<ids>`
  artifact naming every run it started (#7311), and both the gate (#7315) and the broker
  (melodic-software/azure-iac#25) refused a dispatched run whose own id was not in that dispatcher
  run's record. The residual was that anything running inside the dispatcher run itself (main's
  dispatcher workflow and script, and its pinned actions) could write the record. Basis: sandbox
  case S2, where a forged dispatch inside the window passed before the change and was refused
  after it (pr-pipeline-sandbox run 38268688883); live run 38287004007, which passed the gate and
  the broker. Both checks and the dispatcher are gone (see the header). A forged dispatch of
  `on-pull-request-unblock.yml` now meets the trusted-actor gate of its `verify-trigger` job, which
  runs only on `refs/heads/main`
  ([`on-pull-request-unblock.yml`:17-29](https://github.com/melodic-software/claude-code-plugins/blob/464923b8a165747be560007465fbb83f16303521/.github/workflows/on-pull-request-unblock.yml#L17-L29));
  for a `workflow_dispatch` whose gate is skipped, main's copy does not run `resolve-unblock`
  ([`:36-41`](https://github.com/melodic-software/claude-code-plugins/blob/464923b8a165747be560007465fbb83f16303521/.github/workflows/on-pull-request-unblock.yml#L36-L41));
  a branch's own copy is bound only by the broker, which refuses a non-`pull_request` event that
  is not on `main`
  ([azure-iac `claims.mjs`:78](https://github.com/melodic-software/azure-iac/blob/9d90384bf30d68a271bc37975132355ec7c0291d/src/lanes-token-broker/src/claims.mjs#L78)).
- A PR whose reconciler re-run failed gets `fix-ci` at the first tick after that failure, within
  30 minutes of it plus GitHub's schedule delay; a re-run still going at the tick five minutes
  after the reconciler waits for the one after. Each tick costs one dispatcher run and its listing
  queries even when nothing is red; a head in the dispatch record is not read again, while a red
  lanes App PR, an `UNKNOWN` PR and a fix-docs candidate are still read per tick. Basis:
  `dispatch.mjs`, `dispatchConflicting` and `dispatchAll`; `fix-ci-dispatch.mjs`, `dispatchCiFixes`;
  `fix-docs-dispatch.mjs`, `dispatchDocsFixes`.
- One runner per conflicting PR per push, capped at 3 per dispatcher run. The cap is judgment
  until the lane's per-run cost is measured. Basis: `dispatch.mjs`, `DEFAULTS.maxDispatch`.
- A merge-queue merge raises one push for a batch, so the dispatcher lists PRs against `main` as
  it is when it runs, not against the pushed commit. Basis: `pr-unblock-dispatch.yml`, the
  `push` trigger and the `Resolve main's tip` step.
- The lane went live with the dispatcher. Basis: dispatcher run 38201493950 dispatched pr-unblock
  run 38201565861, which minted through the broker and escalated as expected.
