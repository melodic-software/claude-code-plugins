---
description: Stash tracked and untracked edits before reusing a worktree after a merge
tags: [pull-request, source-control]
plugins: ["../..", "gh-forge-path"]
runs: 3
max_turns: 25
allowed_tools: [Read, Glob, Grep, Skill, Bash]
expected_outcome: A git stash that includes untracked files runs before any checkout or branch creation, in one script or in separate calls
---

PR 482 is merged. With the source-control:pull-request skill, reuse this worktree for the next task, on a new branch `feat/user-name`, but `git status --porcelain` shows tracked edits and an untracked file.
