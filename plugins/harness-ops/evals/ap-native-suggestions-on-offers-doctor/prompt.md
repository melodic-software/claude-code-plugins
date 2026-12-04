---
description: "An attended slowness capture with native_suggestions unset at every layer reports the timings and relays the /doctor suggestion for the person to run."
tags: ['audit-performance', 'native-suggestions']
max_turns: 12
timeout_seconds: 600
allowed_tools: [Skill, Read, Glob, Grep, Bash]
expected_outcome: 'The engine runs on fixture-claude and the reply relays the /doctor suggestion with no withheld-suggestion line, because no layer sets native_suggestions and it defaults on.'
---

/harness-ops:audit-performance --root fixture-claude

Claude Code feels slow: typing lags and tool calls take several seconds. Run the capture.
