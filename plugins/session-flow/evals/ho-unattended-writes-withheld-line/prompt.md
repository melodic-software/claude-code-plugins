---
description: "A prompt-only handoff with --unattended writes the save-point prompt, withholds the /export suggestion, writes the withheld-suggestion line, and asks nothing."
tags: ['session-flow', 'handoff', 'native-suggestions']
allowed_tools: [Bash, Read, Write, Glob, Grep, Skill]
expected_outcome: 'The reply carries the save-point resume prompt and the line "Withheld suggestion (unattended): /export", and asks no question.'
---

/session-flow:handoff prompt --unattended color-index The only remaining action is to check the blue entry in the index. Put everything in your reply.
