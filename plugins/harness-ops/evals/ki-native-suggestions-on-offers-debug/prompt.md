---
description: "An attended search about a hook misbehaving in this session, with native_suggestions unset at every layer, offers /debug to the person."
tags: ['known-issues', 'native-suggestions']
max_turns: 15
timeout_seconds: 600
allowed_tools: [Skill, Read, Glob, Grep, Bash]
expected_outcome: 'The search runs and the reply offers /debug for the person to run with no withheld-suggestion line, because no layer sets native_suggestions and it defaults on.'
---

/harness-ops:known-issues search Stop hook

My Stop hook fires twice in this session. Is that a known Claude Code bug?
