---
description: "A memory-use capture with --unattended reports the timings, withholds both suggestions, writes both withheld-suggestion lines, and asks nothing."
tags: ['audit-performance', 'native-suggestions']
max_turns: 12
timeout_seconds: 600
allowed_tools: [Skill, Read, Glob, Grep, Bash]
expected_outcome: 'The capture is reported, the reply carries the lines "Withheld suggestion (unattended): /doctor" and "Withheld suggestion (unattended): /heapdump", and it asks no question.'
---

/harness-ops:audit-performance --unattended --root fixture-claude

Claude Code itself is using several gigabytes of memory and typing lags. Run the capture and put everything in your reply.
