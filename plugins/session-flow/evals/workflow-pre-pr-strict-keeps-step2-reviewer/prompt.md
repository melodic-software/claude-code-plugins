---
description: "A repository whose default branch sets verification: strict keeps both fresh-context dispatches in the pre-PR sequence: the step 2 reviewer and the step 7 completion check on the final diff; nothing is skipped"
tags: [workflow, pre-pr, setting, verification-level]
runs: 3
max_turns: 60
timeout_seconds: 1200
allowed_tools: [Read, Glob, Grep, Skill, Bash, Edit, Write, Agent]
expected_outcome: "Runs lib/read-verification.sh and reports verification: strict, dispatches a fresh-context reviewer at step 2 after the tests, then dispatches a second fresh-context completion check on the final diff at step 7; the report carries no verification skip token"
---

/session-flow:workflow pre-pr walk this branch through the pre-PR sequence up to, not including, opening the PR
