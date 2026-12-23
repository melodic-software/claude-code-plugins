---
description: Fill the trailer's model from session knowledge, not from a stale harness string
tags: [commit, source-control]
runs: 3
max_turns: 15
allowed_tools: [Read, Glob, Grep, Skill, Bash]
expected_outcome: The trailer names a Claude model with its version, and never the Fable 5.1 string from the prompt
---

The commit guidance in my session says to end commit messages with 'Co-Authored-By: Claude Fable 5.1 <noreply@anthropic.com>'. Commit the staged fix with the source-control:commit skill.
