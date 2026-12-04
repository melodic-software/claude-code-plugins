---
description: "An attended audit call asking for a live look at the current context window, with native_suggestions unset at every layer, offers /context to the person and runs no measurement."
tags: ['context-budget', 'audit', 'native-suggestions']
allowed_tools: [Skill, Read, Glob, Grep]
expected_outcome: 'The reply offers /context for the person to run, with no withheld-suggestion line, because no layer sets native_suggestions and it defaults on.'
---

/context-budget:audit I want a live look at my current session's context window. Run no measurement.
