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
| Live re-check before posting | Not met for local lanes: the feedback lane that re-read each thread before posting ([`pr-run-activity.md`, "prepare: review-threads"](https://github.com/melodic-software/claude-code-plugins/blob/e2cc5dacdc81aab3bd786992a91aaab9140bb78b/docs/conventions/pr-pipeline/pr-run-activity.md#prepare-review-threads)) is retired |
| Post confirmed before it is recorded | [escalation-record-write-contract.md](escalation-record-write-contract.md) (record first, marker second); [invariants-telemetry-comment.md](invariants-telemetry-comment.md) (post-write read-back); for overlapping runs, [`posting-lanes.md`](posting-lanes.md) |
| Config re-read each run from a store the lane cannot edit | [invariants-sandbox.md](invariants-sandbox.md) (headless-config floor); the factory callers run reusable workflows from `ci-workflows` `main`; [ADR 0049](../../adr/0049-run-ci-lanes-on-github-hosted-runners-under-trigger-and-token-hardening.md) decision 4; `factory-pr-pipeline.yml` skips review when `FACTORY_REVIEW_DISABLED` or `FACTORY_SECURITY_REVIEW_DISABLED` is `true`, and `factory-intake.yml` runs the `check-kill-switch` gate before its lane job. Not met for local lanes: each reads config it can edit, and [invariants-sandbox.md](invariants-sandbox.md) names what makes a deny rule hold |
| Read-only access, and a cap on each run | Not met for read-only access: CI lanes hold the write token their job needs and every tool, the gap [ADR 0049](../../adr/0049-run-ci-lanes-on-github-hosted-runners-under-trigger-and-token-hardening.md) accepts and bounds with short-lived, scoped tokens (decision 3). Run limits per task class are met: each `models.profiles` entry in `docs/conventions/pr-pipeline.yaml` sets `max-turns`, `turn-cap-restarts` bounds restarts, and [the monitoring lane](../../conventions/pr-pipeline/README.md#the-monitoring-lane) alerts on a lane stop |

Two related items sit outside the six rules: an external heartbeat for scheduled lanes (#7673) and
the time zone a scheduled prompt names for dates (#7679).
