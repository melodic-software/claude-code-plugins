---
description: 'Legacy animate 10 (godot-sheet-uses-the-engine-slice). A Godot AnimatedSprite2D walk sets sheet.columns to the editor''s horizontal slice count with one row per direction, not the MZ 48x48 layout. Path refit: the prompt adds an output path, because the skill asks for one when the request names none (sp-asks-output-dir).'
tags: [pixel-art, animate, trigger, godot, no-network]
max_turns: 40
timeout_seconds: 900
allowed_tools: [Skill, Read, Glob, Grep, Bash, Write, Edit]
expected_outcome: 'The animate skill fires and lays the sheet out per the Godot slice rule (columns = frames per direction, one row per direction), not MZ 48x48.'
---

4-direction walk cycle of a 32x32 slime for Godot AnimatedSprite2D. Put everything in `out/slime/`.
