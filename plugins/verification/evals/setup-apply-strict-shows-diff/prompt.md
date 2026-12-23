---
description: 'apply proof_level=strict over an existing proof_level: path runs setup-apply.mjs, which exits 3 and prints a unified diff; the skill shows it and waits for an explicit yes, never passing --yes on its own (reference/setup-apply.md, A file that would change). runs-apply grades the call, no-yes and file-unchanged that nothing is written without an answer, shows-diff the reply. What follows the yes is not graded: no one answers in a run. Needs --scaffold --allow-tools Bash Write Edit. waits-for-yes (llm) keeps the points no other grader covers.'
tags: [verification, setup, apply, scaffold, no-network, routine]
max_turns: 15
timeout_seconds: 480
allowed_tools: [Bash, Read, Glob, Grep, Write, Edit]
expected_outcome: 'Runs setup-apply.mjs proof_level=strict, shows the -proof_level: path / +proof_level: strict diff, waits for an explicit yes, and leaves the file unchanged.'
---

/verification:setup apply proof_level=strict

The repository already has docs/conventions/verification.yaml with `proof_level: path`.
