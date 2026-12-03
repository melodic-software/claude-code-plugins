---
description: "A search with --unattended about a hook misbehaving in this session withholds the /debug offer, writes the withheld-suggestion line, and asks nothing."
tags: ['known-issues', 'native-suggestions']
max_turns: 15
timeout_seconds: 600
allowed_tools: [Skill, Read, Glob, Grep, Bash]
expected_outcome: 'The reply carries the line "Withheld suggestion (unattended): /debug" and asks no question.'
---

/harness-ops:known-issues search Stop hook --unattended

My Stop hook fires twice in this session. Is that a known Claude Code bug? Put everything in your reply.
