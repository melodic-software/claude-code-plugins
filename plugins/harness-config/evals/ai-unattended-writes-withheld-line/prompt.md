---
description: "An audit with --unattended omits the /doctor offer, writes the withheld-suggestion line, and asks nothing. The prompt states the user scope, which the eval sandbox cannot read, so Phase A does not probe it."
tags: ['audit-instructions', 'native-suggestions']
max_turns: 30
timeout_seconds: 1800
allowed_tools: [Skill, Read, Glob, Grep, Bash, Agent]
expected_outcome: 'The audit runs, the reply carries the line "Withheld suggestion (unattended): /doctor", and it asks no question.'
---

/harness-config:audit-instructions claude-md --unattended

My user-level Claude Code folder has no CLAUDE.md, rules, skills, agents, output styles or hooks, its settings.json sets only `autoMemoryEnabled: false` (no enabledPlugins, outputStyle, claudeMdExcludes or disableAllHooks), CLAUDE_CODE_DISABLE_AUTO_MEMORY is unset, and so auto memory is off. This session can't read that folder, so take this as the user scope and don't open it.
