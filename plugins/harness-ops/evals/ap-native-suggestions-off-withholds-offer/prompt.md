---
description: "The memory-use capture in a repository whose team harness-ops.yaml sets native_suggestions: off reports the timings and makes neither the /doctor nor the /heapdump suggestion, writing nothing in their place."
tags: ['audit-performance', 'native-suggestions']
max_turns: 12
timeout_seconds: 600
allowed_tools: [Skill, Read, Glob, Grep, Bash]
expected_outcome: 'The capture is reported and the reply names no /doctor or /heapdump suggestion and no withheld-suggestion line, because docs/conventions/harness-ops.yaml sets native_suggestions: off.'
---

/harness-ops:audit-performance --root fixture-claude

Claude Code itself is using several gigabytes of memory and typing lags. Run the capture.
