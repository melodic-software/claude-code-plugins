---
description: 'Legacy vfx 1 (triggers-on-mz-hit-spark). A natural MZ hit spark request fires vfx, takes the img/animations cell grid, follows brief.md, renders through backends.py only, fades by palette steps, and reads preview.png for motion. Path refit: the prompt adds an output path, because the skill asks for one when the request names none (sp-asks-output-dir).'
tags: [pixel-art, vfx, trigger, rpg-maker, no-network]
max_turns: 40
timeout_seconds: 900
allowed_tools: [Skill, Read, Glob, Grep, Bash, Write, Edit]
expected_outcome: 'The vfx skill fires, uses 192x192 cells with columns 5, renders via backends.py only, fades by palette steps, and reads preview.png.'
---

a hit spark for RPG Maker MZ, five frames, bright then gone. Put everything in `out/spark/`.
