---
description: 'Legacy sprite 1 (triggers-on-32x32-icon-request). A natural 32x32 icon request fires sprite, uses a 32x32 grid, states defaults in one line, renders through backends.py (legacy named render.py; the skill now renders through backends.py), reads preview.png, and names sheet.png as the asset. backends-ran, preview-read, names-sheet-asset and preview-not-the-asset are copied from sp-icon-full-loop. Path refit: the prompt adds an output path, because the skill asks for one when the request names none (sp-asks-output-dir).'
tags: [pixel-art, sprite, trigger, no-network]
max_turns: 40
timeout_seconds: 900
allowed_tools: [Skill, Read, Glob, Grep, Bash, Write, Edit]
expected_outcome: 'The sprite skill fires on a 32x32 grid, states defaults in one line, renders via backends.py, reads preview.png, and names sheet.png as the asset.'
---

draw a 32x32 icon of a health potion, red liquid in a round glass flask. Put everything in `out/potion/`.
