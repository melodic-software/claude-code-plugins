---
description: "An attended run with native_suggestions on in the team harness-ops.yaml, relays the /doctor and /skill-doctor suggestions for the person to run."
tags: ['audit-skill-visibility', 'native-suggestions']
max_turns: 10
timeout_seconds: 420
allowed_tools: [Skill, Read, Glob, Grep, Bash]
expected_outcome: 'The audit runs over ./plugins and the reply relays the /doctor and /skill-doctor suggestions with no withheld-suggestion line, because docs/conventions/harness-ops.yaml sets native_suggestions: on.'
---

/harness-ops:audit-skill-visibility

Can the model see the skills in plugins/? Put everything in your reply.
