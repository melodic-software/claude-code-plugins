---
description: 'Legacy ui 1 (triggers-on-mz-window-skin). A natural MZ window skin request fires ui, places the Window.png regions in one 192x192 frame, follows brief.md, renders through backends.py only, keeps the 9-slice corners solid, and names sheet.png as the asset. Path refit: the prompt adds an output path, because the skill asks for one when the request names none (sp-asks-output-dir).'
tags: [pixel-art, ui, trigger, rpg-maker, no-network]
max_turns: 40
timeout_seconds: 900
allowed_tools: [Skill, Read, Glob, Grep, Bash, Write, Edit]
expected_outcome: 'The ui skill fires, places Window.png regions in one 192x192 frame, renders via backends.py only, keeps solid corners, and names sheet.png as the asset.'
---

make an RPG Maker MZ window skin, dark wood with a gold frame. Put everything in `out/window/`.
