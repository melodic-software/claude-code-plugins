---
description: "An attended search about a hook misbehaving in this session, with native_suggestions on in the team harness-ops.yaml, offers /debug to the person. Tagged no-network: the sandbox blocks the GitHub search, and both graders read only the offer lines, never a search result."
tags: ['known-issues', 'native-suggestions', 'no-network']
max_turns: 15
timeout_seconds: 600
allowed_tools: [Skill, Read, Glob, Grep, Bash]
expected_outcome: 'The search is attempted (the sandbox may block GitHub) and the reply offers /debug for the person to run with no withheld-suggestion line, because docs/conventions/harness-ops.yaml sets native_suggestions: on.'
---

/harness-ops:known-issues search Stop hook

My Stop hook fires twice in this session. Is that a known Claude Code bug?
