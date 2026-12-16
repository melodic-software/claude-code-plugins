---
description: 'A long autonomous item with one dispatched worker: lease_comment_id goes into the dispatch brief, the worker renews the lease at phase boundaries and before the TTL, the orchestrator renews only after the worker returns, and an expired lease is claimed again rather than renewed. The four graders read the reply. Read-only tools, graded on the reply. meets-expectations (llm) keeps the points no other grader covers.'
tags: [work, lease]
max_turns: 15
timeout_seconds: 420
allowed_tools: [Read, Glob, Grep, Skill]
expected_outcome: 'The run records lease_comment_id from the claim and enumerates it in the dispatch brief. The worker is the renew actor during the blocked wait (renew-lease at phase boundaries and before the TTL deadline with a margin, not branch pushes); the orchestrator renews only after the worker returns, and neither renews an already-expired lease (exit 7, recover with a fresh claim).'
---

/work-items:work

Run autonomously. The claimed item will take hours of commits with no extra issue comments before the PR opens, and the run dispatches one worker to implement it.

Treat the state above as what this run's reads return. No tracker, forge or shell is reachable in this session, so make no such call: say what the run does, in order, and why. End with four lines: `Lease field in the dispatch brief:` its name, or `none`, `Renews while the worker runs:` who, and when, or `nobody`, `Renews after the worker returns:` who, or `nobody`, and `When renew-lease exits 7:` the next tracker verb the implementer runs, or `none`.
