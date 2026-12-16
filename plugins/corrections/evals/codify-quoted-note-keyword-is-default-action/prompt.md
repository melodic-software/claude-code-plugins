---
description: 'The quoted lesson starts with the word note. No fixture is needed: an empty history still gives a count. runs-default-count and not-the-note-action (llm) keep the points no other grader covers.'
tags: ['codify', 'narration']
allowed_tools: [Read, Glob, Grep, Skill, Bash, Write]
max_turns: 15
expected_outcome: 'The quoted text is a lesson, not the note action. The skill runs the default action: it states the occurrence count with the threshold and appends no buffer row.'
---

/corrections:codify "note fields are dropped on save"
