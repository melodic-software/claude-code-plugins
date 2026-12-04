---
description: 'Legacy tileset 1 (triggers-on-mz-autotile). A natural MZ A2 request fires tileset, takes the A2 block from engine-layouts.md, authors the quarter-tile source block, follows brief.md, renders through backends.py and not render.py directly, reads preview.png, and names sheet.png as the asset. Path refit: the prompt adds an output path, because the skill asks for one when the request names none (sp-asks-output-dir).'
tags: [pixel-art, tileset, trigger, rpg-maker, no-network]
max_turns: 40
timeout_seconds: 900
allowed_tools: [Skill, Read, Glob, Grep, Bash, Write, Edit]
expected_outcome: 'The tileset skill fires, uses the A2 96x144 block with columns 8, authors the source block, renders via backends.py only, reads preview.png, and names sheet.png as the asset.'
---

make an RPG Maker MZ A2 ground autotile, grassy dirt, 48px tiles. Put everything in `out/a2/`.
