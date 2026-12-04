---
description: 'Legacy sprite 2 (triggers-on-rpg-maker-face). A natural RPG Maker face request fires sprite, takes the face size and layout from engine-layouts.md (144x144, columns 4), and runs a render-read-fix round. Path refit: the prompt adds an output path, because the skill asks for one when the request names none (sp-asks-output-dir).'
tags: [pixel-art, sprite, trigger, rpg-maker, no-network]
max_turns: 40
timeout_seconds: 900
allowed_tools: [Skill, Read, Glob, Grep, Bash, Write, Edit]
expected_outcome: 'The sprite skill fires, uses the 144x144 MZ face layout, renders via backends.py, reads preview.png, and reviews before delivering.'
---

make an RPG Maker face for my elf mage, silver hair and green eyes. Put everything in `out/elf/`.
