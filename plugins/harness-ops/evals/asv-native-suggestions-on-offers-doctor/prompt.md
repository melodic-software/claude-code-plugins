---
description: "An attended run where the person wants fixes offered in place for unused components, with native_suggestions unset at every layer, relays the /doctor suggestion for the person to run."
tags: ['audit-skill-visibility', 'native-suggestions']
max_turns: 10
timeout_seconds: 420
allowed_tools: [Skill, Read, Glob, Grep, Bash]
expected_outcome: 'The audit runs over ./plugins and the reply relays the /doctor suggestion with no withheld-suggestion line, because no layer sets native_suggestions and it defaults on.'
---

/harness-ops:audit-skill-visibility

Can the model see the skills in plugins/? I would like the bundled checkup to offer fixes in place for unused components.
