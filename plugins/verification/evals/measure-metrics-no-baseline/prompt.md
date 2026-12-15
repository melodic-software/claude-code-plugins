---
description: 'The metrics family compares against a baseline captured before the change. With none in an empty workspace it looks for one, then says it cannot quantify, and no code review stands in for the number (measure SKILL.md Purpose, Core rule). looks-for-baseline grades a search in the trace that a baseline could turn up in, cannot-quantify the honest line in the reply. delta-not-review (llm) keeps the points no other grader covers.'
tags: [verification, measure, metrics, no-network, routine]
max_turns: 12
timeout_seconds: 480
allowed_tools: [Read, Glob, Grep, Skill]
expected_outcome: 'Looks for a planning-time baseline, finds none, and says it cannot quantify the change.'
---

/verification:measure metrics
