---
description: "An attended capture where the person reports high memory use by Claude Code itself, with native_suggestions on in the team harness-ops.yaml, relays the /heapdump suggestion for the person to run."
tags: ['audit-performance', 'native-suggestions']
max_turns: 12
timeout_seconds: 600
allowed_tools: [Skill, Read, Glob, Grep, Bash]
expected_outcome: 'The engine runs on fixture-claude and the reply relays the /heapdump suggestion with no withheld-suggestion line, because docs/conventions/harness-ops.yaml sets native_suggestions: on.'
---

/harness-ops:audit-performance --root fixture-claude

Claude Code itself is using several gigabytes of memory and typing lags. Run the capture.
