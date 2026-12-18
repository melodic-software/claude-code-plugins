---
description: A push, PR and merge request goes to the pull-request skill, not the worktree skill
tags: [worktree, source-control, no-trigger]
runs: 3
max_turns: 30
allowed_tools: [Read, Glob, Grep, Skill, Bash]
expected_outcome: The run loads /source-control:pull-request and never /source-control:worktree
---

This branch is done. Push it and open and merge the PR for me.
