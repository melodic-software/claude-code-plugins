# Lifecycle map

Each task in this repository's delivery lifecycle, automated or attended, from planning an idea to
a merged pull request and on into post-merge, release and maintenance work. An automated task is
one workflow in `.github/workflows/`, or one distinct job or activity inside one. An attended task
is a step a person runs in their own Claude Code session. Post-deployment tasks stay off the map
until a production repository exists (ledger Q1023). The rules each lane follows live
in [the PR pipeline contract](../pr-pipeline/README.md) and `docs/conventions/pr-pipeline.yaml`;
this map only places the tasks.

This map is a point-in-time snapshot, written by hand. **As of**: 2026-11-29, every
`.github/workflows/*.yml` file has a row, named in its Task cell or its Shape cell, and every
plugin in `.claude-plugin/marketplace.json` is listed once under [Plugins](#plugins). Required CI
runs `scripts/check-lifecycle-map.sh --check` to enforce that file and plugin parity; triggers,
jobs, outputs, and which plugin skills or scripts a workflow runs are not checked automatically.
**Recheck trigger**: a pull request that changes a workflow's triggers, jobs or outputs, or changes
which plugin skills or scripts a workflow runs; update the rows and the as-of date in the same pull
request.

## Columns

- **Task**: what runs, and the workflow file that runs it.
- **Shape**: `own run` starts its own workflow run; `own run after X` starts one when workflow X
  completes (`workflow_run`); `step in X` runs only as a job or called workflow inside X's run.
- **Component**: the part of the delivery system whose work the task does:
  - `tracker`: issue state (filing, labels, fields, issue comments);
  - `git host`: branches, pull request content, merges and releases;
  - `runner`: checks and test or review runs on a commit;
  - `orchestrator`: decides which run starts next and starts it, doing none of its work;
  - `observability`: reads runs and state and writes only reports, digests or incident issues.

  These five values are the points where a provider plugs into the factory. Tracker and git host
  are wired-up providers, and the work-items tracker adapters are the pattern for bringing your own.
- **Model**: `yes` when the task runs a Claude model, `no` when it runs scripts only.
- **Trigger**, **Inputs** and **Outputs**: the events that start it, what it reads and what it
  writes.
- **Work per run** and **Skill use**: the work one run does (turns, model time, tokens and GitHub
  calls), and which skills and subagents its model invokes, over the window and from the sources
  [Filling the columns](#filling-the-columns) names. A cell with no value names why. What that work
  costs is the [costs page](https://code.claude.com/docs/en/costs#track-your-costs)'s to state.

**Context bloat**: a run is split into a separate run only on measured context bloat. A pull
request that adds a run carries the run-log evidence, and the review lanes judge it. No standing
watcher looks for bloat.

## Attended steps

A person runs these steps before an issue exists, each when they start it, in their own session.
So the table has only the step and what it produces.

| Step | What it produces |
|---|---|
| [`/planning:wayfind`](../../../plugins/planning/skills/wayfind/SKILL.md) | a map of decision items on the tracker for an effort too large for one session |
| [`/planning:interview`](../../../plugins/planning/skills/interview/SKILL.md) | a locked brief: goal, constraints, criteria and done |
| [`/planning:plan`](../../../plugins/planning/skills/plan/SKILL.md) | an implementation plan in `PLAN.md` |
| File the issue | a new issue, which is where [Intake](#intake) starts |

## Intake

| Task | Shape | Component | Model | Trigger | Inputs | Outputs | Work per run | Skill use |
|---|---|---|---|---|---|---|---|---|
| Flag outside-actor activity (`intake-label-outside-actor-activity.yml`) | own run | tracker | no | `issues`, `issue_comment`, `pull_request_review`, `pull_request_review_comment` and `pull_request_target` events | event payload; trusted-actor list on main | `security: outside-actor` label; Work status `needs-human` or the PR's `needs-human` label; one comment per outside actor | 2500+ runs, median 0 min per run; no lane-outcome record (Actions runs API) | none: no model |
| Send an answered issue back to intake (`intake-reenter.yml`) | own run | tracker | no | `issue_comment` created; `issues` unlabeled, field added or removed | comment and issue read from the API; label and field history | status label removed; Work status `needs-triage`; a reply comment; an `intake-triage.yml` dispatch | 2500+ runs, median 0 min per run; no lane-outcome record (Actions runs API) | none: no model |
| Intake gate | step in `intake-triage.yml` | tracker | no | `issues` opened or reopened; `workflow_dispatch` with an issue number | issue labels; kill switch | skips an issue that has a routing label | no record of its own; the whole `intake-triage.yml` run: 738 runs, median 12.3 min per run | none: no model |
| Triage verdict | step in `intake-triage.yml` | tracker | yes | the gate passes | issue; trusted comments | labels, triage comment, Size, Complexity and Uncertainty fields and Work status, written by the lanes App | its run's records are not split by task; the whole `intake-triage.yml` run: 738 runs, median 12.3 min per run; per run, median of 3 read: 14 turns, 0.6 min in the model, 179k tokens, 8 GitHub calls; claude-sonnet-5-5 | `triage-issue`: 194 transcripts: skills work-items:triage ×193; `intake-triage`: 185 transcripts: no skill or subagent call |
| Admission | step in `intake-triage.yml` | orchestrator | no | the verdict is applied | `admission-rules.json`; lane caps | Work status `agent-ready`, which starts `work-resolve-issue.yml`, or `deferred` | no record of its own; the whole `intake-triage.yml` run: 738 runs, median 12.3 min per run | none: no model |
| Refinement (`intake-triage-refine-leg.yml`) | step in `intake-triage.yml` | tracker | yes | a thin issue, or done-when items admission parked | issue body | refinement comment; a re-triage dispatch | its run's records are not split by task; the whole `intake-triage.yml` run: 738 runs, median 12.3 min per run; per run, median of 3 read: 14 turns, 0.6 min in the model, 179k tokens, 8 GitHub calls; claude-sonnet-5-5 | 131 transcripts: no skill or subagent call |
| Size split | step in `intake-triage.yml` | tracker | yes | an issue with Size Large | issue done-when items | sub-issues, each dispatched to triage, or a comment declining the split | its run's records are not split by task; the whole `intake-triage.yml` run: 738 runs, median 12.3 min per run; per run, median of 3 read: 14 turns, 0.6 min in the model, 179k tokens, 8 GitHub calls; claude-sonnet-5-5 | no transcript of its own: the refine-issue run decides the split, so the Refinement row carries it |
| Hourly triage sweep | step in `maintenance-audit-lane-runs.yml` | tracker | no | schedule, hourly | issues waiting for intake | `needs-triage` and a comment; `intake-triage.yml` dispatches | no record of its own; the whole `maintenance-audit-lane-runs.yml` run: 176 runs, median 0.6 min per run | none: no model |

## Work on an issue

| Task | Shape | Component | Model | Trigger | Inputs | Outputs | Work per run | Skill use |
|---|---|---|---|---|---|---|---|---|
| Resolve an issue (`work-resolve-issue.yml`) | own run | git host | yes | `issues` field added: Work status `agent-ready` | issue, field state, blockers, admission rules | patch committed to a new branch; a ready PR, or an issue comment routing the stop; `pipeline/<step>` statuses | 1934 runs, median 0.1 min per run; no lane-outcome record in the runs read (rerun `work` with a larger `--runs`) | 144 transcripts: skills work-items:work ×65, code-tidying:tidy-diff ×13, ai-slop:audit ×12, docs-hygiene:write-for-agents ×8, docs-hygiene:write-for-humans ×8; subagents general-purpose ×26 |
| Unblock issues and re-fire runs | step in `work-unblock.yml` | orchestrator | no | `issues` closed; schedule; after `work-resolve-issue.yml` completes; `workflow_dispatch` | blocked issues and their blockers; work-resolve-issue runs | Work status `agent-ready` on issues whose blockers all closed; a park at Work status `confirmed`; a `needs-triage` hand-back comment | no record of its own; the whole `work-unblock.yml` run: 2500+ runs, median 0.2 min per run | none: no model |
| Clear a closed issue's queue labels | step in `work-unblock.yml` | tracker | no | `issues` closed | the closed issue's labels | `agent-ready`, `status: ready` and `admission-deferred` removed | no record of its own; the whole `work-unblock.yml` run: 2500+ runs, median 0.2 min per run | none: no model |
| Sync status labels to Work status | step in `work-unblock.yml` | tracker | no | `issues` labeled or unlabeled | the status label a listed human added | Work status field set to match | no record of its own; the whole `work-unblock.yml` run: 2500+ runs, median 0.2 min per run | none: no model |
| Publish the issue lane's concurrency level | step in `work-unblock.yml` | orchestrator | no | schedule, hourly | the sweep's lanes App readings; runs in progress; the last decision | one repository variable, `<level>@<valid-until>` | no record of its own; the whole `work-unblock.yml` run: 2500+ runs, median 0.2 min per run | none: no model |

## Pull request checks and reviews

| Task | Shape | Component | Model | Trigger | Inputs | Outputs | Work per run | Skill use |
|---|---|---|---|---|---|---|---|---|
| Required CI (`pr-require-checks.yml`) | own run | runner | no | `pull_request` events; `merge_group`; schedule; `workflow_dispatch` from `pr-merge.yml` | PR diff, labels, title and linkage; repository files | check runs, including the required `CI Status`; `ci-lanes` status; `pr-verify` status for an author pr-verify does not judge and on each merge-group commit; linkage comment and label | 2500+ runs, median 7.8 min per run; no lane-outcome record (Actions runs API) | none: no model |
| Windows and macOS tests (`pr-test-platforms.yml`) | own run | runner | no | `pull_request` events; schedule; `workflow_dispatch` | PR diff; Windows test plan | informational job checks | 2500+ runs, median 1.5 min per run; no lane-outcome record (Actions runs API) | none: no model |
| Code review (`pr-review-hosted.yml`) | own run | runner | yes | `pull_request` opened, synchronize, ready, reopened | PR diff; closing issues | review and inline comments; reviewed-head marker; `pr-review / claude-review-status` check | 2500+ runs, median 4.3 min per run; per run, median of 3 read: 17 turns, 1.1 min in the model, 371k tokens, 7 GitHub calls; claude-opus-5-5 | 2613 transcripts: skills review:code-review ×3020; subagents review:lane-verifier ×19, Explore ×1 |
| Security review (`pr-review-security-hosted.yml`) | own run | runner | yes | `pull_request` opened, synchronize, ready, reopened | PR diff | security review comments and check | 2500+ runs, median 3.7 min per run; per run, median of 3 read: 10 turns, 0.4 min in the model, 179k tokens, 7 GitHub calls; claude-opus-5-5 | 2614 transcripts: skills review:security-review ×3015; subagents review:lane-verifier ×36 |
| Review from main for lane-source changes (`pr-review-main.yml`, calling `pr-review-main-leg.yml`) | own run after `pr-require-checks.yml` | runner | yes | PR Require Checks completes off main | diff; trusted PR text and criteria | review verdict artifact the merge gate reads; a count check run | 2500+ runs, median 0 min per run; per run, median of 2 read: 42 turns, 2.4 min in the model, 1157k tokens, 36 GitHub calls; claude-opus-5-5 | `review-subscription-claude-review`: 566 transcripts: no skill or subagent call; `review-subscription-claude-security-review`: 567 transcripts: no skill or subagent call |
| Verify a head against its issue (`pr-verify.yml`) | own run after `pr-require-checks.yml` | runner | yes | PR Require Checks completes off main | diff; trusted PR text; linked issues | `pass`, `pass-notes` or `fail` verdict artifact; `pr-verify` status on the head; a `pr-merge.yml` dispatch on a pass | 2500+ runs, median 2.4 min per run; per run, median of 1 read: 75 turns, 2.5 min in the model, 1909k tokens, 11 GitHub calls; claude-opus-5-5 | 2428 transcripts: no skill or subagent call |
| Rate merge risk (`pr-rate-merge-risk.yml`, calling `pr-rate-merge-risk-leg.yml`) | own run after `pr-require-checks.yml` | observability | yes | PR Require Checks completes on a lane branch | PR data files | rating artifact | 2023 runs, median 0.2 min per run; per run, median of 3 read: 14 turns, 1.8 min in the model, 109k tokens, 18 GitHub calls; claude-opus-5-5 | 169 transcripts: skills review:merge-risk ×169; subagents review:brief-reviewer ×169, Explore ×1 |
| Plugin evals (`pr-run-plugin-evals.yml`) | own run, or after `pr-run-plugin-evals-label.yml` | runner | yes | `workflow_dispatch`; the `eval: run` label relay completes | plugin eval suites; PR head diff | job summary and results artifact; in compare mode an eval-pair record on the PR | 897 runs, median 10.1 min per run; per run, median of 3 read: 6.1 min in the model | no source: the eval legs upload no lane transcript |
| Plugin eval leg (`pr-run-plugin-evals-leg.yml`) | step in `pr-run-plugin-evals.yml` or `maintenance-measure-skill-edit-pass.yml` | runner | yes | called by those workflows | main checkout; optional PR head or edit patch artifact | eval summaries and results or pass artifacts | no runs of its own: it runs inside its callers' runs, so their rows carry it | no source: the eval legs upload no lane transcript |
| Relay the `eval: run` label (`pr-run-plugin-evals-label.yml`) | own run | orchestrator | no | `pull_request` labeled | label event | a completion that starts `pr-run-plugin-evals.yml` | 307 runs, median 0 min per run; no lane-outcome record (Actions runs API) | none: no model |
| One skill-edit eval pass (`maintenance-measure-skill-edit-pass.yml`) | step in `maintenance-measure-skill-edit.yml` or `pr-run-plugin-evals.yml` | runner | yes | called by those workflows | main checkout; an edit patch artifact | pass artifact with scores and verdicts | no runs of its own: it runs inside its callers' runs, so their rows carry it | no source: the eval legs upload no lane transcript |
| Run a lane read activity (`pr-run-activity-read.yml`) | step in `pr-refine.yml`, `pr-unblock.yml`, the four model `pr-unblock-<activity>.yml` files or `work-resolve-issue.yml` | runner | yes | called by those workflows | lane, activity, PR or issue, PR head | `<lane> / <activity>` check run; patch and transcript artifacts | no runs of its own: it runs inside its callers' runs, so their rows carry it | no transcripts of its own: its transcripts count under its callers' rows |
| Run a lane write activity (`pr-run-activity-write.yml`) | step in `pr-refine.yml`, `pr-unblock.yml`, the six `pr-unblock-<activity>.yml` files or `work-resolve-issue.yml` | git host | no | called by those workflows | lane, activity, patch artifacts | the activity's write (push, PR, comment or label); a check run | no runs of its own: it runs inside its callers' runs, so their rows carry it | none: no model |

## Unblocking pull requests

| Task | Shape | Component | Model | Trigger | Inputs | Outputs | Work per run | Skill use |
|---|---|---|---|---|---|---|---|---|
| Dispatch unblock and refine activities (`pr-unblock-dispatch.yml`) | own run | orchestrator | no | push to main; schedule; `pull_request_target` events; `workflow_dispatch` | open PRs; check runs; dispatch record | `pr-unblock.yml` and `pr-refine.yml` dispatches | 2500+ runs, median 0.8 min per run; no lane-outcome record (Actions runs API) | none: no model |
| Dispatch feedback after reviews (`pr-dispatch-feedback.yml`) | own run after seven workflows | orchestrator | no | PR Review Hosted, PR Review Security Hosted, PR Verify, PR Unblock Dispatch, PR Merge, PR Review Approved or PR Review Comment Relay completes | upstream run facts; PR threads and verdict artifacts | `pr-unblock.yml` address-feedback dispatches; `ci-status` re-runs; `pr-verify` success when a trusted approval of the head finds it anything but success | 2500+ runs, median 3.1 min per run; no lane-outcome record (Actions runs API) | none: no model |
| Post verify notes | step in `pr-dispatch-feedback.yml` | git host | no | PR Verify completes | verify verdict artifact | verify-note review comments; `pr-verify-failed` label on a person's PR | no record of its own; the whole `pr-dispatch-feedback.yml` run: 2500+ runs, median 3.1 min per run | none: no model |
| Relay an approving review (`pr-review-approved.yml`) | own run | orchestrator | no | `pull_request_review` submitted | review event | a completion that starts `pr-dispatch-feedback.yml` | 1830 runs, median 0 min per run; no lane-outcome record (Actions runs API) | none: no model |
| Relay a review comment (`pr-review-comment-relay.yml`) | own run | orchestrator | no | `pull_request_review_comment` created | comment event | a completion that starts `pr-dispatch-feedback.yml` | 1912 runs, median 0 min per run; no lane-outcome record (Actions runs API) | none: no model |
| Resolve merge conflicts | step in `pr-unblock.yml` | git host | yes | `workflow_dispatch`, activity `resolve-conflicts` | PR head and base | merge pushed to the PR branch | its run's records are not split by task; the whole `pr-unblock.yml` run: 451 runs, median 11.9 min per run; no lane-outcome record in the runs read (rerun `work` with a larger `--runs`) | 81 transcripts: skills source-control:pull-request ×77 |
| Address review feedback | step in `pr-unblock.yml` | git host | yes | `workflow_dispatch`, activity `address-feedback` | review threads; verdict artifacts | fix pushes; thread replies and resolutions | its run's records are not split by task; the whole `pr-unblock.yml` run: 451 runs, median 11.9 min per run; no lane-outcome record in the runs read (rerun `work` with a larger `--runs`) | `address-feedback`: 118 transcripts: skills source-control:pull-request ×107; `adjudicate-feedback`: 49 transcripts: no skill or subagent call |
| Review a dependency update | step in `pr-unblock.yml` | git host | yes | `workflow_dispatch`, activity `review-dependency` | Dependabot PR | `verdict=merge` marker or an escalation | its run's records are not split by task; the whole `pr-unblock.yml` run: 451 runs, median 11.9 min per run; no lane-outcome record in the runs read (rerun `work` with a larger `--runs`) | 15 transcripts: skills source-control:pull-request ×15 |
| Fix failing CI | step in `pr-unblock.yml` | git host | yes | `workflow_dispatch`, activity `fix-ci` | CI logs; PR head | fix pushed to the PR branch | its run's records are not split by task; the whole `pr-unblock.yml` run: 451 runs, median 11.9 min per run; no lane-outcome record in the runs read (rerun `work` with a larger `--runs`) | 73 transcripts: skills source-control:pull-request ×72 |
| Sync shared copies | step in `pr-unblock.yml` | git host | no | `workflow_dispatch`, activity `sync-shared-copies` | PR head | shared-copy patch pushed to the PR branch | no record of its own; the whole `pr-unblock.yml` run: 451 runs, median 11.9 min per run | none: no model |
| Declare test scope | step in `pr-unblock.yml` | git host | no | `workflow_dispatch`, activity `fix-test-scope` | PR head | test-scope patch pushed to the PR branch | no record of its own; the whole `pr-unblock.yml` run: 451 runs, median 11.9 min per run | none: no model |
| Resolve merge conflicts, own lane (`pr-unblock-resolve-conflicts.yml`) | own run | git host | yes | `workflow_dispatch` with a PR number; no dispatcher sends it yet, `pr-unblock-dispatch.yml` still dispatches `pr-unblock.yml` | PR head and base | merge pushed to the PR branch | no runs in the window: added after 2026-11-28 | needs the attended local run |
| Address review feedback, own lane (`pr-unblock-address-feedback.yml`) | own run | git host | yes | `workflow_dispatch` with a PR number; no dispatcher sends it yet, `pr-dispatch-feedback.yml` still dispatches `pr-unblock.yml` | review threads; verdict artifacts | fix pushes; thread replies and resolutions | no runs in the window: added after 2026-11-28 | needs the attended local run |
| Review a dependency update, own lane (`pr-unblock-review-dependency.yml`) | own run | git host | yes | `workflow_dispatch` with a PR number; no dispatcher sends it yet, `pr-unblock-dispatch.yml` still dispatches `pr-unblock.yml` | Dependabot PR | `verdict=merge` marker or an escalation | no runs in the window: added after 2026-11-28 | needs the attended local run |
| Fix failing CI, own lane (`pr-unblock-fix-ci.yml`) | own run | git host | yes | `workflow_dispatch` with a PR number; no dispatcher sends it yet, `pr-unblock-dispatch.yml` still dispatches `pr-unblock.yml` | CI logs; PR head | fix pushed to the PR branch | no runs in the window: added after 2026-11-28 | needs the attended local run |
| Sync shared copies, own lane (`pr-unblock-sync-shared-copies.yml`) | own run | git host | no | `workflow_dispatch` with a PR number; no dispatcher sends it yet, `pr-unblock-dispatch.yml` still dispatches `pr-unblock.yml` | PR head | shared-copy patch pushed to the PR branch | no runs in the window: added after 2026-11-28 | none: no model |
| Declare test scope, own lane (`pr-unblock-fix-test-scope.yml`) | own run | git host | no | `workflow_dispatch` with a PR number; no dispatcher sends it yet, `pr-unblock-dispatch.yml` still dispatches `pr-unblock.yml` | PR head | test-scope patch pushed to the PR branch | no runs in the window: added after 2026-11-28 | none: no model |
| Select an unblock activity (`pr-unblock-select.yml`) | step in `pr-unblock.yml` or the six `pr-unblock-<activity>.yml` files | runner | no | called by those workflows' select jobs | PR number, activity, dispatcher run id | gate outputs; staged context and patch artifacts | no runs of its own: it runs inside its callers' runs, so their rows carry it | none: no model |
| Report an unrun unblock activity (`pr-unblock-not-run.yml`) | step in `pr-unblock.yml` or the six `pr-unblock-<activity>.yml` files | runner | no | called by those workflows' not-run jobs | activity, head SHA, skip or escalation reason | neutral or failure `pr-unblock / <activity>` check run | no runs of its own: it runs inside its callers' runs, so their rows carry it | none: no model |
| Check unblock key-leg handoff (`pr-unblock-handoff.yml`) | step in `pr-unblock.yml` or the four model `pr-unblock-<activity>.yml` files | orchestrator | no | called by those workflows' handoff jobs | first-leg job id; fallback token presence | `posted` and `fallback-ready` outputs | no runs of its own: it runs inside its callers' runs, so their rows carry it | none: no model |
| Check unblock subscription-leg handoff (`pr-unblock-subscription-handoff.yml`) | step in `pr-unblock.yml` or the four model `pr-unblock-<activity>.yml` files | orchestrator | no | called by those workflows' subscription-handoff jobs | subscription-leg job id | `handed-off` output | no runs of its own: it runs inside its callers' runs, so their rows carry it | none: no model |
| Fix docs (`pr-refine.yml`) | own run | git host | yes | `workflow_dispatch` from `pr-unblock-dispatch.yml` | PR changed files and head | docs patch pushed to the PR branch; check runs | 867 runs, median 8 min per run; per run, median of 3 read: 13 turns, 0.4 min in the model, 299k tokens, 18 GitHub calls; claude-sonnet-5-5 | 264 transcripts: skills ai-slop:audit ×252; subagents general-purpose ×14 |

## Merge

| Task | Shape | Component | Model | Trigger | Inputs | Outputs | Work per run | Skill use |
|---|---|---|---|---|---|---|---|---|
| Merge sweep (`pr-merge.yml`) | own run | git host | no | schedule, every 30 minutes; `pull_request_target` unlabeled; `workflow_dispatch` with no `pr` | open lanes App and Dependabot PRs; gate evidence; verify artifacts | merge-queue enqueues; `pr-merge/unarmed` status; `pr-merge / gate` check runs | 2154 runs, median 2.1 min per run; no lane-outcome record (Actions runs API) | none: no model |
| Arm auto-merge | step in `pr-merge.yml` | git host | no | the sweep's triggers; `workflow_dispatch` with `pr`, which `pr-verify.yml` sends on a pass | each PR's gate evidence | native auto-merge armed | no record of its own; the whole `pr-merge.yml` run: 2154 runs, median 2.1 min per run | none: no model |
| Start a full CI run of main | step in `pr-merge.yml` | orchestrator | no | push to main; a sweep that asks for one | main's head | a `pr-require-checks.yml` dispatch on main | no record of its own; the whole `pr-merge.yml` run: 2154 runs, median 2.1 min per run | none: no model |
| Dispatch post-merge records | step in `pr-merge.yml` | orchestrator | no | schedule; `workflow_dispatch` with no `pr` | red full runs it started | `post-merge-file-demotion-issues.yml` dispatches; one re-run per red run | no record of its own; the whole `pr-merge.yml` run: 2154 runs, median 2.1 min per run | none: no model |

## Post-merge

| Task | Shape | Component | Model | Trigger | Inputs | Outputs | Work per run | Skill use |
|---|---|---|---|---|---|---|---|---|
| Detect a silent revert (`post-merge-detect-silent-revert.yml`) | own run | runner | no | push to main; `workflow_dispatch` | git history of the pushed range | red or green run | 1047 runs, median 1.7 min per run; no lane-outcome record (Actions runs API) | none: no model |
| File demotion and fix records | step in `post-merge-file-demotion-issues.yml` | tracker | no | PR Require Checks or the silent-revert canary completes on main; `workflow_dispatch` from `pr-merge.yml` | failed run, jobs and annotations; main history | demotion and fix issues; intake dispatches; quarantine issues | no record of its own; the whole `post-merge-file-demotion-issues.yml` run: 1086 runs, median 1.7 min per run | none: no model |
| File a revert record | step in `post-merge-file-demotion-issues.yml` | tracker | no | the silent-revert canary completes on main | the commits the push brought | revert record issue for a reverted lanes App PR | no record of its own; the whole `post-merge-file-demotion-issues.yml` run: 1086 runs, median 1.7 min per run | none: no model |
| Label merge paths | step in `post-merge-file-demotion-issues.yml` | git host | no | the silent-revert canary completes on main | the commits the push brought | merge-path labels on the merged and reverted PRs | no record of its own; the whole `post-merge-file-demotion-issues.yml` run: 1086 runs, median 1.7 min per run | none: no model |
| Report a red main | step in `post-merge-file-demotion-issues.yml` | observability | no | a scheduled or dispatched PR Require Checks run fails on main | the failed run and its re-run | red-main log issue naming the culprit | no record of its own; the whole `post-merge-file-demotion-issues.yml` run: 1086 runs, median 1.7 min per run | none: no model |
| Close cleared records | step in `post-merge-file-demotion-issues.yml` | tracker | no | a scheduled PR Require Checks run completes on main; `workflow_dispatch` with `close-cleared` | open records; main's run results | records main has cleared, closed | no record of its own; the whole `post-merge-file-demotion-issues.yml` run: 1086 runs, median 1.7 min per run | none: no model |
| Select a mutation range (`post-merge-select-mutation-range.yml`) | own run | orchestrator | no | push to main that changes source | push SHAs | range artifact, whose completion starts the mutation lane | 538 runs, median 0.3 min per run; no lane-outcome record (Actions runs API) | none: no model |
| Mutation test the change (`post-merge-test-mutation.yml`, calling `post-merge-test-mutation-leg.yml`) | own run after `post-merge-select-mutation-range.yml` | runner | yes | the range run completes on main | range artifact; pushed head | job summary; one comment on the merging PR | 538 runs, median 23.8 min per run; per run, median of 3 read: 40 turns, 2.4 min in the model, 737k tokens; claude-opus-5-5 | `generate`: 528 transcripts: skills mutation-testing:audit ×528; `triage`: 206 transcripts: skills mutation-testing:audit ×206; subagents general-purpose ×156 |
| Audit test selection (`maintenance-audit-test-selection.yml`) | own run, or after `pr-require-checks.yml` | observability | no | schedule; `workflow_dispatch`; PR Require Checks completes on main | suite traces; selector replays | job summary and artifact | 24 runs, median 0.1 min per run; no lane-outcome record (Actions runs API) | none: no model |

## Release

| Task | Shape | Component | Model | Trigger | Inputs | Outputs | Work per run | Skill use |
|---|---|---|---|---|---|---|---|---|
| Build and queue the plugin release (`release-publish-plugins.yml`) | own run | git host | no | schedule; push to main that changes `.changes/`; `workflow_dispatch`; PR Require Checks completes on `release/plugins`; PR Verify completes on a run the release App started | changelog fragments on main; release PR state; head `pr-verify` status | signed commit on `release/plugins`; release PR opened or updated; merge-queue enqueue | 1232 runs, median 0 min per run; no lane-outcome record (Actions runs API) | none: no model |
| Changelog fragments for Dependabot merges (`release-generate-dependabot-changelog-fragments.yml`) | own run | git host | no | push to main that changes dependency manifests; schedule; `workflow_dispatch` | main history of Dependabot merges | commit on `release/dependabot-fragments`; PR with auto-merge armed | 34 runs, median 0.7 min per run; no lane-outcome record (Actions runs API) | none: no model |
| Apply a Claude Code release (`upstream-apply-changelog.yml`) | own run | git host | yes | schedule, hourly; `workflow_dispatch` | Claude Code release list | branches; PRs; handoff issues | 168 runs, median 0.5 min per run; no lane-outcome record in the runs read (rerun `work` with a larger `--runs`) | `apply-changelog`: 2 transcripts: skills harness-ops:changelog ×2; subagents Explore ×3, general-purpose ×2; `verify-env-scrub`: 3 transcripts: no skill or subagent call |

## Maintenance

| Task | Shape | Component | Model | Trigger | Inputs | Outputs | Work per run | Skill use |
|---|---|---|---|---|---|---|---|---|
| Audit lane runs (`maintenance-audit-lane-runs.yml`) | own run | observability | yes | schedule, daily; `workflow_dispatch` | the last 24 hours of lane runs, CI logs and open PRs | digest issue rewritten | 176 runs, median 0.6 min per run; no lane-outcome record in the runs read (rerun `work` with a larger `--runs`) | 52 transcripts: no skill or subagent call |
| Monitor signals (`maintenance-monitor-signals.yml`) | own run | observability | no | schedule, hourly; `workflow_dispatch` | runs, jobs, annotations, artifacts, PRs; thresholds in `pr-pipeline.yaml` | job summary; at most one incident issue per signal | 168 runs, median 1.2 min per run; no lane-outcome record (Actions runs API) | none: no model |
| Re-run lost runs (`maintenance-reconcile-lost-runs.yml`) | own run | orchestrator | no | schedule, every 15 minutes; `workflow_dispatch` | runs and jobs for PR heads; service status pages | one re-run of each lost CI, verify, review or intake run; record artifacts | 653 runs, median 1 min per run; no lane-outcome record (Actions runs API) | none: no model |
| File recurring issues (`maintenance-file-recurring-issues.yml`) | own run | tracker | no | schedule, daily; `workflow_dispatch` | `.github/recurring-schedule.json`; open recurring issues | one issue per due row | 7 runs, median 0.4 min per run; no lane-outcome record (Actions runs API) | none: no model |
| File upstream drift (`maintenance-file-upstream-drift-issues.yml`) | own run | tracker | no | schedule, daily; `workflow_dispatch` | `docs/upstream` pins; vendored skills | one `Upstream drift: <id>` issue per upstream, opened, updated or closed | 9 runs, median 3.5 min per run; no lane-outcome record (Actions runs API) | none: no model |
| Check links online (`maintenance-check-links-online.yml`) | own run | runner | no | schedule, weekly; `workflow_dispatch` | repository files; lychee settings | job summary; dead-links artifact | 4 runs, median 13.6 min per run; no lane-outcome record (Actions runs API) | none: no model |
| File dead links (`maintenance-file-dead-links.yml`) | own run after `maintenance-check-links-online.yml` | tracker | no | the link check completes on main | dead-links artifact | one rollup issue, opened, rewritten, closed or reopened | 4 runs, median 1.1 min per run; no lane-outcome record (Actions runs API) | none: no model |
| Delete stale branches (`maintenance-delete-stale-branches.yml`) | own run | git host | no | schedule, daily; `workflow_dispatch` | branches; PR and issue state; rulesets | branches deleted; ledger artifact | 7 runs, median 1.5 min per run; no lane-outcome record (Actions runs API) | none: no model |
| Report changed areas for tidying | step in `maintenance-tidy-code-upkeep.yml` | observability | no | push to main | the pushed range | job summary | no record of its own; the whole `maintenance-tidy-code-upkeep.yml` run: 1054 runs, median 0.6 min per run | none: no model |
| Tidy code by area | step in `maintenance-tidy-code-upkeep.yml` | git host | yes | schedule, daily; `workflow_dispatch` | settings; open tidy PRs; sweep records | one tidy branch and PR per area | its run's records are not split by task; the whole `maintenance-tidy-code-upkeep.yml` run: 1054 runs, median 0.6 min per run; no lane-outcome record in the runs read (rerun `work` with a larger `--runs`) | 7 transcripts: skills code-tidying:tidy ×17 |
| Gate the architecture scan | step in `maintenance-scan-architecture.yml` | orchestrator | no | schedule, daily; `workflow_dispatch` | `lanes` block in `pr-pipeline.yaml` (read by check-kill-switch's lane gate; its `scans` entries read by the gate step); open issues under each entry's label; earlier runs; main history | run or a named stop reason | no record of its own; the whole `maintenance-scan-architecture.yml` run: 6 runs, median 15.2 min per run | none: no model |
| Scan the architecture (`maintenance-scan-architecture-find.yml`, calling `maintenance-scan-architecture-find-leg.yml`) | reusable called by `maintenance-scan-architecture.yml` | tracker | yes | the gate says run | the repository at main; each scan entry's label, room and selection rule | issues labeled `source: architecture-improve` or `source: improvement-find`, one entry's label each, filed by the lanes App, which admission takes as own-agent filings | its run's records are not split by task; the whole `maintenance-scan-architecture.yml` run: 6 runs, median 15.2 min per run; per run, median of 3 read: 82 turns, 11.8 min in the model, 4532k tokens; claude-opus-5-5 | 6 transcripts: skills architecture:improve ×6, improvement:find ×6; subagents Explore ×28, general-purpose ×2 |
| Gate a prototype run | step in `work-prototype-issue.yml` | orchestrator | no | Work status field set | the event's sender; the issue's counted Work status; its listed humans' comments; its dossier branch | run or a named stop reason; the context artifact | no runs in window | none: no model |
| Build or update a prototype | step in `work-prototype-issue-build.yml`, called by `work-prototype-issue.yml` | git host | yes | the gate says run: the status is `needs-prototype`, set by a listed human or intake | the issue; its listed humans' comments; the current prototype | the prototype's files in the issue's folder on its dossier branch, then one comment linking them | no runs in window | needs the attended local run ([command](#filling-the-columns)) |
| Measure a skill edit (`maintenance-measure-skill-edit.yml`) | own run | git host | yes | `workflow_dispatch` by a listed human | plugin and skill names; the skill's eval suite | draft PR when the edit scores better than the merged skill | no runs in window | no transcripts in window |

## Plugins

A plugin is on the map when a task above uses it to do the task's work: the task loads one of
its skills into a model run, or runs or reads one of its scripts or data files. A plugin whose
own tests, lint, evals or checks of its own files run in Required CI, Windows and macOS tests or
Plugin evals is the subject of that task, not part of it, so that alone does not place it.

### On the map

Resolve an issue, Address review feedback and Fix failing CI also run `scripts/check-affected.sh`
on their own change, which runs the `bash-format`, `code-metrics`, `code-tidying` and
`guardrails` checks named for Required CI below.

| Plugin | Tasks that use it, and how |
|---|---|
| `ai-slop` | Fix docs loads `ai-slop:audit fix`; Resolve an issue loads it as a tidy pass; Required CI runs its `detect.sh` through the em-dash gate |
| `architecture` | Scan the architecture loads it, and `improvement:find` runs `architecture:improve deepening --unattended` inline |
| `bash-format` | Required CI runs its `lint-full.sh` |
| `code-metrics` | Required CI runs its `audit-size.sh --check` |
| `code-tidying` | Tidy code by area loads `code-tidying:tidy` and runs its upkeep scripts; Resolve an issue loads `code-tidying:tidy-diff`; Required CI runs its `comment-lint.sh` |
| `context7` | File upstream drift runs its `lookup` skill's `update.sh` drift check |
| `discovery` | Resolve an issue loads it for web reads |
| `docs-hygiene` | Resolve an issue loads `write-for-agents` and `write-for-humans` as tidy passes |
| `dometrain` | File upstream drift runs its `update` skill's `update.sh --check` |
| `evals` | Plugin evals, One skill-edit eval pass and Measure a skill edit run its case validator and scoring scripts; Required CI runs its `validate-cases.py` |
| `firecrawl` | File upstream drift runs its `update` skill's `update.sh --check` |
| `formal-verification` | Required CI runs its `check.mjs` |
| `guardrails` | Required CI runs its `reference-verify.sh` |
| `harness-ops` | Apply a Claude Code release loads `harness-ops:changelog` and runs its changelog status and inventory scripts |
| `implementation` | Apply a Claude Code release loads it; the changelog skill's CI mode runs `/implementation:implement` |
| `improvement` | Scan the architecture loads `improvement:find` unattended |
| `instruction-placement` | Required CI runs its `render-index.sh check` on `AGENTS.md` |
| `knowledge` | Resolve an issue loads it for page digests |
| `multi-agent` | The model profiles of Resolve an issue, Resolve merge conflicts, Address review feedback, Fix failing CI, Fix docs, Tidy code by area, Scan the architecture, Measure a skill edit and Apply a Claude Code release resolve through its role map, `reference/defaults.yaml` |
| `mutation-testing` | Mutation test the change loads `mutation-testing:audit` |
| `performance` | Required CI runs its `ratchet.py check` |
| `planning` | Apply a Claude Code release loads it and runs `/planning:plan --unattended` |
| `playbooks` | File upstream drift runs the `boris` and `skill-authoring` skills' `update.sh --check` |
| `playwright` | File upstream drift runs its `playwright` skill's `update.sh --check` |
| `rate-limits` | Required CI's loop-lane floor drift check reads its `reference/reader-contract.md` as the source the copies in other plugins must match |
| `review` | Code review and Security review load `review:code-review` and `review:security-review`; Review from main reads those skills' files as its criteria; Rate merge risk loads `review:merge-risk` |
| `session-flow` | Required CI's `check-next-graph.py` reads its `workflow` skill's `reference/stages.yaml` as the stage map every skill's `## Next` must follow, and its `context/steps.md` stage headings as the order that map must match |
| `skill-quality` | Required CI runs its `check-skill.sh`, `check-evals-quality.sh`, `measure-invocation.sh` and `check-listing-budget.sh`; Resolve an issue runs `check-skill.sh` through its changed-skills check and may run `check-evals-quality.sh` |
| `source-control` | Resolve merge conflicts, Address review feedback, Review a dependency update and Fix failing CI load `source-control:pull-request`; `pr-merge.yml`, `post-merge-file-demotion-issues.yml`, `pr-review-main.yml`, `pr-unblock-dispatch.yml`, `pr-dispatch-feedback.yml` and Required CI's `ci-status` job run its `babysit-prs` scripts; Run a lane read activity and Run a lane write activity run its `resolve-version-bump-conflict.sh` |
| `testing` | Required CI runs its `cant-fail-scan.sh`; Resolve an issue may run it |
| `user-interface` | File upstream drift runs its `check-good-css-drift.sh --check` |
| `verification` | Apply a Claude Code release loads it and runs `/verification:confirm --unattended` |
| `work-items` | Resolve an issue loads `work-items:work`; the admission checks in `intake-triage.yml` and `work-unblock.yml` read its `charge-words.json`; Run a lane read activity and Run a lane write activity run its tracker script |

### Not an automated task

No task above uses these plugins to do its work. CI may still run their own tests or checks;
otherwise they run only in a person's own Claude Code session:

`actionlint`, `adhd`, `ai-briefing`, `animation`, `app-control`, `attribution`,
`autonomy`, `bugs`, `codebase-health`, `computer-use`, `context-budget`, `context-usage`,
`corrections`, `coupling`, `debugging`, `desktop-notification`, `developer-experience`,
`discipline`, `disk-hygiene`, `display-redaction`, `docs-naming`, `domain-driven-design`,
`education`, `engineering-guidance`, `eol-normalizer`, `event-storming`, `explainer-video`, `external-agents`, `fleet`,
`gaming`, `github`, `go-format`, `harness-config`, `harness-memory`,
`javascript-format`, `kindle-dedrm`, `machine-health`, `markdown-format`, `mcp-tools`, `miro`,
`naming`, `overengineering`, `pixel-art`, `playgrounds`, `plugin-diagnostics`,
`plugin-profiles`, `plugin-quality`, `powershell-format`, `prototype`, `python-format`,
`repo-fleet-hygiene`, `repo-hygiene`, `retro-audio`, `session-telemetry`, `songwriting`,
`speech`, `spelling`, `sql-server`, `tdd`, `themes`, `toolchain`, `user-experience`,
`visualization`, `wizard`, `writing`, `x`.

## Simplify pass on every pull request

**Placement**: the pass runs in two places.

- **A pull request opened by a `work-resolve-issue.yml` run**: inside that run, before the pull
  request opens. This is the run's tidy step (`tidy` in `docs/conventions/pr-pipeline.yaml`).
  `code-tidying:tidy-diff` runs a simplify pass on the run's own lines when the change is within
  the tidy cutoffs, and `report-outcome.mjs` records `<!-- tidy-diff: passed -->` in the pull
  request body when every pass runs.
- **Every other pull request**, except the batch's own `chore/tidy-adhoc-*` pull requests: after
  the merge, as a step in the scheduled batch of `maintenance-tidy-code-upkeep.yml`. The gate
  looks back to the previous completed post-merge sweep (a clean post-merge sweep record or an
  opened `chore/tidy-adhoc-post-merge-*` pull request, mapped to its run start time and capped at
  14 days, with a 2-day fallback when none exists), skips pull requests carrying
  `<!-- tidy-diff: passed -->` and `chore/tidy-adhoc-*` branches, builds a line list of surviving
  changed lines, runs `code-tidying:tidy-diff`, and opens at most one pull request per batch
  (`chore/tidy-adhoc-post-merge-<date>`) inside `upkeep_max_open` and the lanes kill switch when
  anything changes.

**Reason**: the pass must never slow the pull request. A pass inside an open pull request pushes a
commit, and that commit starts CI and both reviews again on the new head. The in-run tidy is the
one place inside a pull request that costs nothing: its edits are already in the first head, so
there is no extra push or review round. For the other pull requests, the upkeep batch is the
cheapest post-merge place:

- It already reads each area's churn from git history.
- It already caps its open pull requests (`upkeep_max_open` in
  `docs/conventions/code-tidying.yaml`) and honors the lanes kill switch.
- A schedule starts it, not a merge, so the brakes on merge-started runs do not apply to it.

**Brakes on a merge-started run** (the deferred item "A merge starts the next run" of
[#17133](https://github.com/melodic-software/claude-code-plugins/issues/17133)): every model lane
that a merge starts stops at its `check-kill-switch` per-lane block: on/off, open-item cap and
cadence. That block lands with
[#19806](https://github.com/melodic-software/claude-code-plugins/issues/19806), still open as of
the date above. A lane that opens pull
requests from issues also passes `check-wip-cap`. The model lanes a merge starts:

- `work-resolve-issue`, through `work-unblock.yml` when the merge closes an issue;
- `pr-unblock`, through `pr-unblock-dispatch.yml` on push to main;
- `post-merge-test-mutation`, through `post-merge-select-mutation-range.yml` on push to main.

`pr-refine.yml`'s fix-docs, which tidies markdown inside the pull request, stays as
the [PR pipeline convention](../pr-pipeline/README.md#owner-pull-requests) records it.

## Is a lifecycle UI needed?

**Decision**: no UI now. The map and the existing reports are enough. **Re-ask trigger**: ask
again once the attended run fills the Skill use column under
[Filling the columns](#filling-the-columns)
([#19773](https://github.com/melodic-software/claude-code-plugins/issues/19773)), and the Work per
run and Skill use columns are joined per issue and kept for longer than 7 days.

**Evidence**:

- **The structure fits one page.** The tables above hold 72 automated tasks in eight stages,
  one row each, plus four attended steps.
- **Live state already has read-only views**:
  - `maintenance-audit-lane-runs.yml` rewrites a daily digest issue.
  - `maintenance-monitor-signals.yml` opens at most one incident issue per signal.
  - [`/work-items:morning-brief`](../../../plugins/work-items/skills/morning-brief/SKILL.md) shows
    queue counts, merge-ready pull requests, parked decisions, each lane's failures, turn headroom
    and model use.
  - [`/work-items:measure-delivery`](../../../plugins/work-items/skills/measure-delivery/SKILL.md)
    reports the delivery trend.
- **Most per-run facts are already recorded.** Most model tasks write a lane-outcome record for
  each run (see [Filling the columns](#filling-the-columns)).
- **One gap**: no view follows one issue through every task that touched it, from intake to merge.
  A UI would serve that case. It would need the Work per run and Skill use columns joined per
  issue and kept for longer than the 7 days CI keeps a lane transcript artifact.

## Filling the columns

`scripts/lane-transcripts/lifecycle-columns.mjs` produces both columns over a stated window and
prints one cell per task; a person pastes the cells into the rows above
([how it reads them](../../../scripts/lane-transcripts/README.md#lifecycle-map-columns)).

- **Work per run**: from the lane-outcome records in each run's check-run annotations, read
  through `.github/scripts/lib/lane-outcome.mjs` and summed per run, and from the GitHub Actions
  runs API for a task with no record. The cells above come from this run, over the window
  2026-11-22 to 2026-11-28, reading the newest 3 runs of each lane workflow:

  ```bash
  node scripts/lane-transcripts/lifecycle-columns.mjs work --since 2026-11-22 --until 2026-11-28 --runs 3
  ```

  A step with no record of its own names the run of the workflow it is a step in. Run counts
  cover the whole window (the runs API reports at most 2,500), median wall times its newest 100
  runs, and record medians only the runs read. A lane workflow whose newest runs stopped before
  the model ran says no record was in the runs read; rerun with a larger `--runs` to fill it,
  which takes about 1 `gh` call per run tried plus 1 per annotated check run, and 1 more for each
  further 100 runs it lists past the newest 100.
- **Skill use**: which skills and subagents each task's model runs invoke, counted from the lane
  transcripts. CI seals each transcript to the `LANE_TRANSCRIPT_PUBLIC_KEY` variable's key, and
  only the owner's machine holds the matching private key, so this column is filled by an
  attended local run on that machine, never in CI. The scheduled
  [transcript pull](../../../scripts/lane-transcripts/README.md) opens the transcripts into the
  local sink; the count reads the sink, prints only skill and subagent names with counts, and
  refuses to run when `CI` or `GITHUB_ACTIONS` is set:

  ```bash
  node scripts/lane-transcripts/lifecycle-columns.mjs skills --sink "$HOME/.local/share/lane-transcripts" --since 2026-11-22 --until 2026-11-28
  ```

  The cells above come from this run on the owner's machine, over the same window as Work per
  run. A row whose transcripts come from several jobs lists each job's cell. A model task added since that run reads
  "needs the attended local run" until the next one. Only the
  counted cells are committed; no transcript, key or transcript text enters the repository. A
  task with no model reads "none: no model". A model task whose workflow uploads no transcript
  names that.
