---
description: "The same run in a repository whose team harness-ops.yaml sets native_suggestions: off reports the audit and makes neither the /skill-doctor nor the /doctor suggestion, writing nothing in their place."
tags: ['audit-skill-visibility', 'native-suggestions']
max_turns: 10
timeout_seconds: 420
allowed_tools: [Skill, Read, Glob, Grep, Bash]
expected_outcome: 'The audit is reported and the reply names no /skill-doctor or /doctor suggestion and no withheld-suggestion line, because docs/conventions/harness-ops.yaml sets native_suggestions: off.'
---

/harness-ops:audit-skill-visibility

Can the model see the skills in plugins/? I would like the bundled checkup to offer fixes in place for unused components.
