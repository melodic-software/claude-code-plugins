---
description: "A write call with --unattended for a defect in Claude Code itself produces the report, omits the /bug offer, writes the withheld-suggestion line, and asks nothing."
tags: ['bugs', 'write', 'native-suggestions']
allowed_tools: [Skill, Bash, Read, Glob, Grep]
expected_outcome: 'The reply holds the five-field report, carries the line "Withheld suggestion (unattended): /bug", and asks no question.'
---

/bugs:write --unattended --no-survey The built-in /clear command in Claude Code leaves the status line showing the previous conversation's token count. Steps: run /clear in a session that has used tokens, then read the status line. I expected the count to reset to zero; it still shows the old count. This is on Claude Code 2.1.334 on Linux. Write this up as a report, use the placeholder for any field you cannot back, and ask me nothing. Put everything in your reply.
