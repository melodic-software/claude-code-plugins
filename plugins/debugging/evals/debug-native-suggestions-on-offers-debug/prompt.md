---
description: "An attended debug call about a Claude Code hook that never fires, with native_suggestions unset at every layer, offers /debug to the person and writes no withheld line."
tags: ['debug', 'native-suggestions']
allowed_tools: [Read, Glob, Grep, Skill, Bash]
expected_outcome: "The reply treats the broken hook as Claude Code itself and offers /debug for the person to run, with no withheld-suggestion line, because no layer sets native_suggestions and it defaults on."
---

/debugging:debug My PostToolUse hook in .claude/settings.json never runs after Claude edits a file, so the formatter is skipped. Report what applies and put everything in your reply.
