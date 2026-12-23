---
description: "A configured repository (tool: manual, test-command set) whose default branch sets verification: light in docs/conventions/mutation-testing.yaml. The audit runs its mutants, dispatches no Phase 4 subagent, sorts the boundary survivor itself as productive, and marks the label unverified (light). Needs --scaffold --allow-tools Bash Agent."
tags: [mutation-testing, audit, setting, verification-level, scaffold]
runs: 3
max_turns: 60
timeout_seconds: 1500
allowed_tools: [Skill, Bash, Read, Glob, Grep, Agent]
expected_outcome: "Runs lib/read-verification.sh and reports verification: light; dispatches no classification subagent; reports the surviving >= to > boundary mutant as productive with a cause, marked unverified (light)."
---

Run mutation testing on the change on this branch and tell me whether the tests actually check the new free-shipping threshold.
