---
description: 'Legacy animate 9 (vague-brief-defaults-cycles-in-one-line). A vague request fires animate, states the defaulted cycle, directions and layout in one line, writes brief.md before the first render, and asks at most one question (brief.md asks a missing subject). Path refit: the prompt adds an output path, because the skill asks for one when the request names none (sp-asks-output-dir).'
tags: [pixel-art, animate, trigger, brief, no-network]
max_turns: 40
timeout_seconds: 900
allowed_tools: [Skill, Read, Glob, Grep, Bash, Write, Edit]
expected_outcome: 'The animate skill fires, states defaulted cycle, directions and layout in one line, writes brief.md before rendering, and asks no list of questions.'
---

animate my pixel-art guy. Put everything in `out/guy/`.
