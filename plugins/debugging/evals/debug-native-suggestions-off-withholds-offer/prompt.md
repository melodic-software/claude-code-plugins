---
description: "An attended debug call about a Claude Code hook that never fires, in a repository whose team debugging.yaml sets native_suggestions: off, makes no /debug offer and writes nothing in its place."
tags: ['debug', 'native-suggestions']
allowed_tools: [Read, Glob, Grep, Skill, Bash]
expected_outcome: "The reply debugs the hook and names no /debug offer and no withheld-suggestion line, because docs/conventions/debugging.yaml sets native_suggestions: off."
---

/debugging:debug My PostToolUse hook in .claude/settings.json never runs after Claude edits a file, so the formatter is skipped. Report what applies and put everything in your reply.
