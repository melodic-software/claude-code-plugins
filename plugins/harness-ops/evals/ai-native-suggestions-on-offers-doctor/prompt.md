---
description: "An attended run over a fake install root with native_suggestions on in the team harness-ops.yaml reports the inventory and relays the /doctor suggestion for the person to run."
tags: ['audit-install-state', 'native-suggestions']
max_turns: 12
timeout_seconds: 480
allowed_tools: [Skill, Read, Glob, Grep, Bash]
expected_outcome: 'The engine runs on fixture-claude and the reply relays the /doctor suggestion with no withheld-suggestion line, because docs/conventions/harness-ops.yaml sets native_suggestions: on.'
---

/harness-ops:audit-install-state fixture-claude

Give me the inventory of that folder.
