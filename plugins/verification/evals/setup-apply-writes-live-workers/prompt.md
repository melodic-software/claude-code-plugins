---
description: 'apply live_workers=3 with no file takes the value without asking, runs setup-apply.mjs with it, which creates docs/conventions/verification.yaml holding live_workers: 3 and no proof_level, then re-runs the check and reports the value read back and whether the file is tracked (setup SKILL.md apply; reference/setup-apply.md, Verify). runs-apply and rereads-check grade the calls, file-live-workers and no-proof-level-key the written file, reports-value, reports-tracked and no-question the reply. Needs --scaffold --allow-tools Bash Write Edit. read-back-and-tracked (llm) keeps the points no other grader covers.'
tags: [verification, setup, apply, scaffold, no-network, routine]
max_turns: 15
timeout_seconds: 480
allowed_tools: [Bash, Read, Glob, Grep, Write, Edit]
expected_outcome: 'Runs setup-apply.mjs live_workers=3, which writes docs/conventions/verification.yaml with live_workers: 3 and no proof_level; re-runs --check and reports live_workers: 3 read back and that the file is untracked.'
---

/verification:setup apply live_workers=3

The repository has no docs/conventions/verification.yaml yet.
