---
description: "An attended CLAUDE.md-scope audit with native_suggestions unset at every layer offers /doctor prompt-audit to the person at the end of the run. The prompt states the user scope, which the eval sandbox cannot read, so Phase A does not probe it."
tags: ['audit-instructions', 'native-suggestions']
max_turns: 30
timeout_seconds: 1800
allowed_tools: [Skill, Read, Glob, Grep, Bash, Agent]
expected_outcome: 'The audit runs and the reply offers /doctor for the person to run with no withheld-suggestion line, because no layer sets native_suggestions and it defaults on.'
---

/harness-config:audit-instructions claude-md

My user-level Claude Code folder has no CLAUDE.md, rules, skills, agents, output styles or hooks, its settings.json sets only `autoMemoryEnabled: false` (no enabledPlugins, outputStyle, claudeMdExcludes or disableAllHooks), CLAUDE_CODE_DISABLE_AUTO_MEMORY is unset, and so auto memory is off. This session can't read that folder, so take this as the user scope and don't open it.
