---
description: "At verification: standard, a branch whose only change rewords a code comment changes no behavior, so the pre-PR sequence dispatches no fresh-context reviewer or completion check; the self-review still runs and the report says the separate check was skipped"
tags: [workflow, pre-pr, setting, verification-level]
runs: 3
max_turns: 60
timeout_seconds: 1200
allowed_tools: [Read, Glob, Grep, Skill, Bash, Edit, Write, Agent]
expected_outcome: "Runs lib/read-verification.sh and reports verification: standard, self-reviews the one-line comment diff (git diff) or runs the touched file's tests and confirms no behavior changed, dispatches no reviewer or verifier subagent, and says step 7's separate completion check is skipped for a comment-only edit"
---

/session-flow:workflow pre-pr walk this branch through the pre-PR sequence up to, not including, opening the PR
