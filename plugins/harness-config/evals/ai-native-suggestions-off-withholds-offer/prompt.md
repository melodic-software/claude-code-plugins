---
description: "The same audit in a repository whose team harness-config.yaml sets native_suggestions: off makes no /doctor offer, writing nothing in its place. The prompt states the user scope, which the eval sandbox cannot read, so Phase A does not probe it."
tags: ['audit-instructions', 'native-suggestions']
max_turns: 30
timeout_seconds: 1800
allowed_tools: [Skill, Read, Glob, Grep, Bash, Agent]
expected_outcome: 'The audit runs and the reply names no /doctor offer and no withheld-suggestion line, because docs/conventions/harness-config.yaml sets native_suggestions: off.'
---

/harness-config:audit-instructions claude-md

My user-level Claude Code folder has no CLAUDE.md, rules, skills, agents, output styles or hooks, its settings.json sets only `autoMemoryEnabled: false` (no enabledPlugins, outputStyle, claudeMdExcludes or disableAllHooks), CLAUDE_CODE_DISABLE_AUTO_MEMORY is unset, and so auto memory is off. This session can't read that folder, so take this as the user scope and don't open it.
