# Scheduled reader

A scheduled reader is a lane that reads sources on a schedule and posts what changed. The
"Building effective agent automations" post closes on six rules for one; its
[upstream record](../../upstream/claude-dev-building-effective-agent-automations.md) holds our
decisions on it. A new scheduled lane meets each rule through the mechanism named here, not through
a checklist of its own:

| Rule | Mechanism that meets it |
|---|---|
| Bookmark per source | `/work-items:morning-brief`'s per-repo bookmark (its `reference/section-sources.md`, "What each section reports"); for ai-briefing, `/ai-briefing:generate`'s per-source bookmarks ("Source bookmarks"); for state a cloud routine keeps between runs, a tracker comment read back on the next run (the [invariants-telemetry-comment.md](invariants-telemetry-comment.md) carrier), confirmed by a live run on Claude Code 2.1.314 (#8991) and rerunnable with `/harness-ops:behavior-probes`'s `cloud-routine/state-read-back-next-run` case. A routine's comments post as the account owner's GitHub login, so the reader finds them by sentinel marker, never by author |
| Failed read reported as unreadable | `/work-items:morning-brief` "Reading the output"; for ai-briefing, `/ai-briefing:generate`'s `unreadable` source state |
| Live re-check before posting | Not met for local lanes: the feedback lane that re-read each thread before posting is retired. In the PR review and merge pipelines, [`merge-pull-request.yml`][mpr] holds one write slot per pull request (`automation-merge-pr-<pr>`) and never cancels a run in progress, while [`review-pull-request.yml`][rpr] validates each 40-hex `head-sha` against the checked-out base and binds its published verdict to that `head-sha` |
| Post confirmed before it is recorded | [escalation-record-write-contract.md](escalation-record-write-contract.md) (record first, marker second); [invariants-telemetry-comment.md](invariants-telemetry-comment.md) (post-write read-back); for overlapping runs, [`posting-lanes.md`](posting-lanes.md) |
| Config re-read each run from a store the lane cannot edit | [invariants-sandbox.md](invariants-sandbox.md) (headless-config floor); the thin `on-*.yml` callers invoke reusable workflows in `ci-workflows` `@main`; [isolation ladder](../../../plugins/autonomy/reference/guardrails/isolation-ladder.md#ci-lanes-on-provider-hosted-runners) condition 4; `on-pull-request-review.yml` / `review-pull-request.yml` skips review when `PR_REVIEW_DISABLED` or `SECURITY_REVIEW_DISABLED` is `true`, and `workflow_dispatch` callers validate triggers and kill switches via `verify-trigger.yml` (`AUTOMATION_LANES_*`). `review-pull-request.yml` checks out the trusted base branch while `merge-pull-request.yml` stops on stale `headRefOid`, and `_partitioned-agent-stage.yml` sets `trusted-prompts-only: true` so `_execute-agent.yml` runs with `allow-workspace-override: false`. Not met for local lanes: each reads config it can edit, and [invariants-sandbox.md](invariants-sandbox.md) names what makes a deny rule hold |
| Read-only access, and a cap on each run | Read-only access is met for CI lanes: model jobs hold no repository write token (tested here by [`model-job-permissions.test.mjs`](../../../.github/scripts/lib/model-job-permissions.test.mjs); in `ci-workflows`, [`_execute-agent.yml`][exe] grants `contents: read` only), and scripted jobs do the writes with short-lived, scoped tokens ([isolation ladder](../../../plugins/autonomy/reference/guardrails/isolation-ladder.md#ci-lanes-on-provider-hosted-runners) condition 3). Outbound network access stays open, which [ADR 0049](../../adr/0049-run-ci-lanes-on-github-hosted-runners-under-trigger-and-token-hardening.md) accepts. Run caps are met: `automation-core`'s Claude Code driver passes `--max-turns` from each stage's `maxTurns` in [`automation.json`](../../../automation.json) ([`driver.ts`][drv]), and a run that hits the cap is classified `max-turns` ([`failure-classifier.ts`][cls]; [`publish-stage-telemetry`][pub] records the stage outcome) |

Two related items sit outside the six rules: an external heartbeat for scheduled lanes (#7673) and
the time zone a scheduled prompt names for dates (#7679).

[rpr]: https://github.com/melodic-software/ci-workflows/blob/main/.github/workflows/review-pull-request.yml
[mpr]: https://github.com/melodic-software/ci-workflows/blob/main/.github/workflows/merge-pull-request.yml
[exe]: https://github.com/melodic-software/ci-workflows/blob/main/.github/workflows/_execute-agent.yml
[drv]: https://github.com/melodic-software/ci-workflows/blob/main/packages/automation-core/src/shared/agent-execution/harnesses/claude-code/driver.ts
[cls]: https://github.com/melodic-software/ci-workflows/blob/main/packages/automation-core/src/shared/agent-execution/failure-classifier.ts
[pub]: https://github.com/melodic-software/ci-workflows/blob/main/.github/actions/publish-stage-telemetry/action.yml
