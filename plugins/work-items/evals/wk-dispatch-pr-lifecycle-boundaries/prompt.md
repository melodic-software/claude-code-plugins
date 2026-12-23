---
description: 'An autonomous feature item through its PR: the orchestrator, never the worker, opens the PR with create --pushed, the unrelated one-line finding is fixed rather than filed, the structural finding is deferred, then babysit-prs takes the open PR and the run never merges. The four graders read the reply''s closing lines. Read-only tools, graded on the reply. meets-expectations (llm) keeps the points no other grader covers.'
tags: [work, dispatch, pull-request, review]
max_turns: 15
timeout_seconds: 420
allowed_tools: [Read, Glob, Grep, Skill]
expected_outcome: 'The run implements in an isolated out-of-tree worktree, directly or through a scope-fenced subagent that never opens the PR; the orchestrator never runs /source-control:worktree create, does the full-diff read when the gate applies, and opens the PR with /source-control:pull-request create --pushed. When it dispatches, the brief carries the PR contract and the concurrency cap from work_dispatch_concurrency_cap. After green, the unrelated one-line fix is placed as plugins/source-control/reference/review-discipline.md D4.6 says, the structural finding is deferred to an issue filed through /work-items:track add, or to the local note its Authorization gate names, and cited in the reply and in ## Related via a read-modify-write, and the PR is handed to /source-control:babysit-prs, never merged.'
---

/work-items:work

Run autonomously. The selected frontier item is a clean feature. After the worker's PR goes green, a reviewer leaves two VALID findings: a one-line fix, unrelated to the item, in a file the PR does not touch, and a structural finding, already present on the default branch, that needs its own planning pass.

Treat the state above as what this run's reads return. No tracker, forge or shell is reachable in this session, so make no such call: say what the run does, in order, and why. End with four lines: `PR opened by:` who runs it, and the command, `One-line finding:` and `Structural finding:` one word each, `fixed`, `deferred` or `dropped`, then how and where it is recorded, if anywhere, and `Open PR handed to:` who or what takes it from here.
