# Lanes overview and execution: execution

A lane is one workflow with one model job; scripted jobs beside it report its check runs. The lane
name is its workflow file stem, and the lane never does another lane's job. Each activity runs
through one of two shared runners:
[`pr-run-activity-read.yml`](../../../../.github/workflows/pr-run-activity-read.yml) for a `read`
effect, with no App key and no OIDC token in the job that runs head code, after a separate job
asks the lanes token broker whether the lane may run, and
[`pr-run-activity-write.yml`](../../../../.github/workflows/pr-run-activity-write.yml) for any other
effect, which gets its effect-scoped App token from the lanes token broker before any head
checkout. No workflow holds the App key. Their job contract is
[`pr-run-activity.md`](../pr-run-activity.md).

Each lane's stage, the effects and gating it may not use, and what it never does are in
[`lane-rules.json`](../../../../.github/actions/resolve-config/lane-rules.json), which the config
reader applies. It is the one list of lane ids: each is its workflow's file stem here, or a lane
another repository's [`lane-grants.json`](../../../../.github/actions/resolve-config/lane-grants.json)
row admits. `lane-registry.json` and `lane-funding.json` key their entries by workflow file, and
`lane-ids.test.mjs` fails when a file names a workflow that is neither a lane nor one it records as
not a lane, such as `maintenance-measure-skill-edit-pass` and `maintenance-scan-architecture-find`
(`workflow_call` reusables), and `work-prototype-issue-build`.

| Lane | Starts on |
|---|---|
| `pr-refine` | a `fix-docs` dispatch from `pr-unblock-dispatch.yml`'s `refine` job, on the PR's own `pull_request_target` event (opened, reopened, ready for review or pushed), for each ready PR that changes Markdown, never had `fix-docs` and is not a `work-resolve-issue` PR tidied in its own run (within the tidy cutoffs), or a trusted human's dispatch; a push to the default branch or the dispatcher's half-hourly tick starts none, and `limits.fix-docs-per-run: 0` turns the dispatches off; on a listed human's event (never the lanes App's) the same job also dispatches each activity `refine-dispatch.activities` lists, from the allowlist in `refine-event-dispatch.mjs` (`fix-marker`), empty by default |
| `pr-review-hosted`, `pr-review-security-hosted` | the PR's own `pull_request` run on a ready head, including the head Refine's push makes |
| `pr-verify` | `workflow_run` on the completion of a successful, or hold-only, `pr-require-checks` run of a same-repository, non-draft PR ([Verifier verdict](../merge/verifier-verdict-trigger-and-spec.md)) |
| `pr-require-checks` | each verify result |
| `pr-unblock-resolve-conflicts`, `pr-unblock-address-feedback`, `pr-unblock-review-dependency`, `pr-unblock-fix-ci`, `pr-unblock-sync-shared-copies`, `pr-unblock-fix-test-scope` | one activity each ([the pr-unblock activity workflows](pr-unblock-activities.md)): a dispatch for each conflicting PR but a Dependabot head (Dependabot rebases its own), each unreviewed review-tier Dependabot PR, and each failing lanes App PR after a push to the default branch or at the dispatcher's half-hourly tick, a dispatch after a review lane finishes on a lanes App PR with an open reviewer-bot thread, a dispatch at the half-hourly tick for a fix request on such a thread or a trusted person's top-level comment addressed to the lane, or a trusted human's dispatch |
| `pr-merge` | final check green, or a hold removed |
| `work-unblock` | an issue closing, by a listed human, and a sweep every 15 minutes ([the work-unblock sweep](work-unblock-sweep-sweep-cadence.md)) of the issues a listed human or a merge (a merged PR or a commit) closed in the last three hours (catching PR merges a bot ran; a sweep whose closed-issue listing fails holds green, and the next one reads back past it), which each finished `work-resolve-issue` run that ran a job also starts, so a freed slot admits the next deferred issue at once; sets Work status `agent-ready` on each issue it blocked that is now unblocked, unheld and owner-ratified; that write starts `work-resolve-issue`. The sweep also restarts or re-fires stopped issue runs (one a merged `Refs:` pull request names after its newest decision comment goes to triage instead) and relabels a red-main fix issue a repeat failure reopened |
| `maintenance-scan-architecture` | its daily schedule, or a dispatch by an account with write access, past its no-model gate job |
| `work-prototype-issue` | a Work status field change by a listed human or the lanes App (intake's `needs-prototype` verdict), past its no-model gate job, which builds only while the issue's counted Work status is `needs-prototype` ([the prototype lane](prototype.md)) |
