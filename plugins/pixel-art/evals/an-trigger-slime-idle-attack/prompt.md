---
description: 'Legacy animate 2 (triggers-on-attack-and-idle-cycles). Idle and attack cycles for a side-scroller enemy: one direction, a held impact frame, and sheet.png, sheet.json and one GIF per cycle named in the reply. Prompt refit: no slime spec exists, so the prompt says to draw it from the description. Path refit: the prompt adds an output path, because the skill asks for one when the request names none (sp-asks-output-dir).'
tags: [pixel-art, animate, trigger, no-network]
max_turns: 40
timeout_seconds: 900
allowed_tools: [Skill, Read, Glob, Grep, Bash, Write, Edit]
expected_outcome: 'The animate skill fires, plans one side-view direction, holds the attack''s impact frame, and names sheet.png, sheet.json, idle and attack GIFs.'
---

animate this sprite: I need an idle and an attack animation for the slime enemy, side-scroller. There is no spec yet, so draw a green slime from this description. Put everything in `out/slime/`.
