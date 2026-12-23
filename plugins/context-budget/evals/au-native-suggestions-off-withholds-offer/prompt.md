---
description: "An audit call asking which skills to turn off and for a live look at the current window, in a repository whose team context-budget.yaml sets native_suggestions: off, makes no /skill-doctor and no /context offer and writes nothing in their place."
tags: ['context-budget', 'audit', 'native-suggestions']
allowed_tools: [Skill, Read, Glob, Grep]
expected_outcome: 'The reply names no /skill-doctor offer, no /context offer, no withheld-suggestion line and no skill to turn off, because docs/conventions/context-budget.yaml sets native_suggestions: off.'
---

/context-budget:audit Which of my skills should I turn off to save context? I also want a live look at my current session's context window. Run no measurement.
