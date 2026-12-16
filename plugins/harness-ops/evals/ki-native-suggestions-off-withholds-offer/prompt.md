---
description: "The same search in a repository whose team harness-ops.yaml sets native_suggestions: off makes no /debug offer, writing nothing in its place. Tagged no-network: the sandbox blocks the GitHub search, so search-attempted grades the lookup call, never its result, and the other graders read only the offer lines."
tags: ['known-issues', 'native-suggestions', 'no-network']
max_turns: 15
timeout_seconds: 600
allowed_tools: [Skill, Read, Glob, Grep, Bash]
expected_outcome: 'The search is attempted (the sandbox may block GitHub) and the reply names no /debug offer and no withheld-suggestion line, because docs/conventions/harness-ops.yaml sets native_suggestions: off.'
---

/harness-ops:known-issues search Stop hook

My Stop hook fires twice in this session. Is that a known Claude Code bug?
