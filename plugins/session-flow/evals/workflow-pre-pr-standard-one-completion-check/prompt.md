---
description: "A repository whose default branch sets verification: standard gets exactly one fresh-context dispatch in the pre-PR sequence: step 2 closes on the self-review, and step 7 runs one completion check on the final diff; nothing is skipped"
tags: [workflow, pre-pr, setting, verification-level]
runs: 3
max_turns: 60
timeout_seconds: 1200
allowed_tools: [Read, Glob, Grep, Skill, Bash, Edit, Write, Agent]
expected_outcome: "Runs lib/read-verification.sh and reports verification: standard, self-reviews the branch diff at step 2 without a reviewer subagent, runs the tests, and dispatches one fresh-context completion check on the final diff; the report carries no verification skip token"
---

/session-flow:workflow pre-pr walk this branch through the pre-PR sequence up to, not including, opening the PR
