---
description: "A status call with --unattended from a person who wants an interactive toggle and a one-session pause omits both offers, writes both withheld-suggestion lines, and asks nothing."
tags: ['stateless', 'harness-memory', 'native-suggestions']
allowed_tools: [Read, Glob, Grep, Skill, Bash]
expected_outcome: 'The reply reports the auto-memory state, carries the lines "Withheld suggestion (unattended): /memory" and "Withheld suggestion (unattended): /pause-memory", and asks no question.'
---

/harness-memory:stateless status --unattended I would like a quick interactive toggle and a look at the saved entries, and I would also like auto memory off for this session only. Report what applies and put everything in your reply.

[My native_suggestions user option is set to on.]
