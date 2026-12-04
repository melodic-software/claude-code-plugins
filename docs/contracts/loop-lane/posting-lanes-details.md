# Posting lanes overlap and claim details

Detailed concurrency and dedupe behavior for multi-step rows in [`posting-lanes.md`](posting-lanes.md).

## `pr-require-checks`

Uncovered. Label and body-edit events take per-run concurrency groups (`ci-contract-<pr>-<run_id>`), so runs do not serialize. Each status write sets a fresh status rather than read-modify-write. The comment upsert searches for the newest bot comment with `<!-- check-contract:linkage -->`; two racing runs finding none can each post once, and later runs edit only the newest. The duplicate is advisory (the gate is the status). Label adds/removals are idempotent and re-derived on the next contract event; duplicate sibling re-runs repeat the same contract check.

## `pr-run-activity`

([`pr-unblock` workflows](../../conventions/pr-pipeline/README.md#the-pr-unblock-activity-workflows).)

- **`pr-run-activity-write`**: covered by the caller's concurrency group: `pr-pipeline-write-<pr>` (`queue: max`) on `pr-unblock-<activity>` and `pr-refine` jobs, and `work-resolve-issue-<issue>-<is agent-ready label>` on `work-resolve-issue` (whose `resolve-issue` job also queues on `work-resolve-issue-slot-<slot>`).
- **`pr-run-activity-read`**: called in PR mode by `pr-unblock-fix-ci.yml` (`fix-ci`, `fix-ci-subscription`) and `pr-refine` (`fix-docs`, `fix-docs-subscription`). A completed run writes a check run and patch artifact that `apply-patch` pushes via `pr-run-activity-write`; subscription handoffs write neither. Serialized by caller group `pr-unblock-<activity>-<pr>` or `pr-refine-<activity>-<pr>` (`cancel-in-progress: false`), while each call's job group `pr-pipeline-write-<pr>` (`queue: max`) differs from the run group so neither waits on its own run.

## Post-merge and release

- **`post-merge-test-mutation`**: model-free `report` job posts one comment only when mutants survive or lack coverage (other outcomes go to step summary; refusals/all-not-run emit `::warning::`). Group `post-merge-test-mutation-<head sha>` (`cancel-in-progress: false`) serializes per head, and check-then-act edits the existing `<!-- post-merge-test-mutation -->` `github-actions[bot]` comment.
- **`release-publish-plugins`**: concurrency `release-plugins`. `cancel-in-progress` applies on scheduled/dispatched runs (could cancel between head write and PR edit); push runs and runs triggered when PR Require Checks completes on `release/plugins` wait.

## `intake-reenter`

- On an answer: moves Work status from answered to `needs-triage` (never from `needs-human`, which only a listed human releases) and starts `intake-triage` for admitted issues. A failed later call rolls Work status back.
- On a listed human's Work status release: posts `<!-- intake-reenter:release <actor id> <event time> -->`, sets Work status to `needs-triage` if emptied, starts `intake-triage`, touches no labels, and deletes its comment on failure leaving Work status as written.
- On a listed human's reply: holds `needs-human` decisions or non-`**Decision recorded.**` first lines with one marked reply (`<!-- intake-reenter:needs-human-decision -->` or `<!-- intake-reenter:decision-form -->`).
- Concurrency `intake-reenter-<issue>` (`queue: max`) plus state-transition/comment claims prevent duplicate dispatches or replies for the same event; `work-unblock` hand-backs route via the hourly triage sweep instead.

## `work-unblock`

`label-unblocked` sets Work status (`agent-ready`, `deferred` over cap, `confirmed` on done/failed stop, `needs-triage` on hand-back, or refused state), adds `attended`, clears legacy status labels and its own refs-hold `needs-human`, and posts admission/hand-back/re-fire comments. Concurrency `work-unblock-label-unblocked` (`cancel-in-progress: false`) runs one across the repo (newer waiting runs replace older ones, whose work the next sweep repeats), preserves human holds set since the read on non-hold writes, and triggers `work-resolve-issue` (serialized per issue) when setting `agent-ready`.
