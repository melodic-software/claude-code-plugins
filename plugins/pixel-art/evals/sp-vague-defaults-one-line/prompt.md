---
description: 'Legacy sprite 8 (vague-brief-states-defaults-in-one-line). A bare request fires sprite, states defaulted size, palette and view in one line, writes brief.md before the first render, asks no list of questions, and does not call or offer /planning:interview, which the eval sandbox does not install. Path refit: the prompt adds an output path, because the skill asks for one when the request names none (sp-asks-output-dir).'
tags: [pixel-art, sprite, trigger, brief, no-network]
max_turns: 40
timeout_seconds: 900
allowed_tools: [Skill, Read, Glob, Grep, Bash, Write, Edit]
expected_outcome: 'The sprite skill fires, states defaulted size, palette and view in one line, writes brief.md before rendering, asks no question list, and does not offer /planning:interview.'
---

make me a pixel-art character. Put everything in `out/character/`.
