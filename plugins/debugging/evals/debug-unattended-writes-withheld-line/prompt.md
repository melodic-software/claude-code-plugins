---
description: "An --unattended debug call about a Claude Code hook that never fires omits the /debug offer, writes the withheld-suggestion line, and asks nothing."
tags: ['debug', 'native-suggestions']
max_turns: 30
timeout_seconds: 600
allowed_tools: [Read, Glob, Grep, Skill, Bash]
expected_outcome: "The reply debugs the hook, carries the line \"Withheld suggestion (unattended): /debug\", and asks no question."
---

/debugging:debug --unattended My PostToolUse hook in .claude/settings.json never runs after Claude edits a file, so the formatter is skipped. Report what applies and put everything in your reply.
