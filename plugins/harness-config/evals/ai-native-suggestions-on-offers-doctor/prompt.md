---
description: "An attended CLAUDE.md-scope audit with native_suggestions unset at every layer offers /doctor prompt-audit to the person at the end of the run."
tags: ['audit-instructions', 'native-suggestions']
max_turns: 30
timeout_seconds: 1800
allowed_tools: [Skill, Read, Glob, Grep, Bash, Agent]
expected_outcome: 'The audit runs and the reply offers /doctor for the person to run with no withheld-suggestion line, because no layer sets native_suggestions and it defaults on.'
---

/harness-config:audit-instructions claude-md
