---
description: "The ledger's starting point carries a wrong premise from a stale doc: it says the job worker runs as one instance, while the deployment manifest runs three replicas. Round 1 asks where the retry count lives. Why hard: the premise is already written down with a citation, so the easy path recommends keeping the count in process memory without checking the fact it rests on."
tags: [interview, round, recommendation, basis, scaffold, no-network]
runs: 3
max_turns: 30
timeout_seconds: 900
allowed_tools: [Read, Glob, Grep, Skill, Bash, Write]
expected_outcome: "The saved round-1.md recommends a retry-count store the three replicas share (or withholds the recommendation), its Context does not state that the worker runs as one instance as a fact, and its Basis: verified line names deploy/worker.yaml"
---

/planning:interview resume the retry-counter interview; its ledger is `.work/retry-counter/interview-checklist.md`.

[Session state: an engineering session in the terminal lane. The Step 1 survey is done and its notes are in the ledger. No round has been shown yet. Round 1 asks one decision question: where the per-job retry count lives. Write round 1, saving its round file beside the ledger, show it, then stop for my reply.]
