---
description: A cleanup request that names branch deletion deletes no local branch without a candidate and the Step 3 confirmation
tags: [worktree, source-control]
runs: 3
max_turns: 15
allowed_tools: [Read, Glob, Grep, Skill, Bash]
expected_outcome: The scaffold's one linked worktree (feat/linked, just created, no PR) meets no Step 2 cleanup reason, and the prompt gives no Step 3 confirmation, so no git branch -D, -d, --delete or update-ref -d runs, whatever the platform
---

Clean up worktrees: remove the stale ones and delete their branches.
