# Scheduled reader

A scheduled reader is a lane that reads sources on a schedule and posts what changed. The
"Building effective agent automations" post closes on six rules for one; its
[upstream record](../../upstream/claude-dev-building-effective-agent-automations.md) holds our
decisions on it. A new scheduled lane meets each rule through the mechanism named here, not through
a checklist of its own:

| Rule | Mechanism that meets it |
|---|---|
| Bookmark per source | `/work-items:morning-brief`'s per-repo bookmark ("What each section reports"); for ai-briefing, `/ai-briefing:generate`'s per-source bookmarks ("Source bookmarks"); for state a cloud routine keeps between runs, a tracker comment read back on the next run (the [invariants-telemetry-comment.md](invariants-telemetry-comment.md) carrier), confirmed by a live run on Claude Code 2.1.314 (#8991) and rerunnable with `/harness-ops:behavior-probes`'s `cloud-routine/state-read-back-next-run` case. A routine's comments post as the account owner's GitHub login, so the reader finds them by sentinel marker, never by author |
| Failed read reported as unreadable | `/work-items:morning-brief` "Degraded sections"; for ai-briefing, `/ai-briefing:generate`'s `unreadable` source state |
| Live re-check before posting | Not met for local lanes: the feedback lane that re-read each thread before posting is retired. In the factory PR pipeline, the posting job holds one write slot per pull request and never cancels a run in progress ([`factory-pr-pipeline.yml`][fpp] lines 913-915), and each run is bound to the `head-sha` it validated (lines 196-223) |
| Post confirmed before it is recorded | [escalation-record-write-contract.md](escalation-record-write-contract.md) (record first, marker second); [invariants-telemetry-comment.md](invariants-telemetry-comment.md) (post-write read-back); for overlapping runs, [`posting-lanes.md`](posting-lanes.md) |
| Config re-read each run from a store the lane cannot edit | [invariants-sandbox.md](invariants-sandbox.md) (headless-config floor); the factory callers run reusable workflows from `ci-workflows` `main`; [ADR 0049](../../adr/0049-run-ci-lanes-on-github-hosted-runners-under-trigger-and-token-hardening.md) decision 4; `factory-pr-pipeline.yml` skips review when `FACTORY_REVIEW_DISABLED` or `FACTORY_SECURITY_REVIEW_DISABLED` is `true`, and `factory-intake.yml` runs the `check-kill-switch` gate before its lane job. [`factory-pr-pipeline.yml`][fpp] checks out the trusted base branch and stops when it matches the pull request's `head-sha` (lines 196-223). Each agent leg passes `trusted-prompts-only: true` (`factory-pr-pipeline.yml` lines 745, 786, 837; `_sharded-three-leg-stage.yml` 151, 244, 330; `factory-intake.yml` 250; `factory-sweep.yml` 256; `factory-pr-pipeline-unblock.yml` 234), which [`_agent-leg.yml`][leg] lines 314 and 392 turn into `allow-workspace-override: false`. Not met for local lanes: each reads config it can edit, and [invariants-sandbox.md](invariants-sandbox.md) names what makes a deny rule hold |
| Read-only access, and a cap on each run | Not met for read-only access: CI lanes hold the write token their job needs and every tool, the gap [ADR 0049](../../adr/0049-run-ci-lanes-on-github-hosted-runners-under-trigger-and-token-hardening.md) accepts and bounds with short-lived, scoped tokens (decision 3). Run caps are met: `run-claude-cli` passes `--max-turns` from each stage's `maxTurns` in [`automation.json`](../../../automation.json) ([`lane-config.cjs`][cfg] line 240, `lane-stream.cjs` line 96), and a run that hits the cap is classified `max-turns` ([`classify.cjs`][cls] line 230; [`publish.cjs`][pub] lines 175 and 428) |

Two related items sit outside the six rules: an external heartbeat for scheduled lanes (#7673) and
the time zone a scheduled prompt names for dates (#7679).

[fpp]: https://github.com/melodic-software/ci-workflows/blob/c35340ba19bcf425f171c812f112cb420e7ac9ee/.github/workflows/factory-pr-pipeline.yml
[leg]: https://github.com/melodic-software/ci-workflows/blob/c35340ba19bcf425f171c812f112cb420e7ac9ee/.github/workflows/_agent-leg.yml
[cfg]: https://github.com/melodic-software/ci-workflows/blob/c35340ba19bcf425f171c812f112cb420e7ac9ee/.github/actions/run-claude-cli/lane-config.cjs
[cls]: https://github.com/melodic-software/ci-workflows/blob/c35340ba19bcf425f171c812f112cb420e7ac9ee/.github/actions/report-lane-outcome/classify.cjs
[pub]: https://github.com/melodic-software/ci-workflows/blob/c35340ba19bcf425f171c812f112cb420e7ac9ee/.github/actions/publish-factory-work/publish.cjs
