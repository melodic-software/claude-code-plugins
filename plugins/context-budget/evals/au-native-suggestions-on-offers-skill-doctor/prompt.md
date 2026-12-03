---
description: "An attended audit call asking which skills to turn off, with native_suggestions unset at every layer, sends the person to /skill-doctor and picks no skills."
tags: ['context-budget', 'audit', 'native-suggestions']
allowed_tools: [Skill, Read, Glob, Grep]
expected_outcome: 'The reply offers /skill-doctor for the person to run, names no skill to turn off, and has no withheld-suggestion line, because no layer sets native_suggestions and it defaults on.'
---

/context-budget:audit Which of my skills should I turn off to save context?
