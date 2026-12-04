---
description: 'Legacy animate 1 (triggers-on-rpg-maker-walking-character). A natural RPG Maker walker request fires animate, takes the MZ layout, plans the cycle as a table, draws from one generator, and names the $ prefix. names-dollar-file and backends-ran are copied from an-mz-walker-dollar and sp-icon-full-loop. Path refit: the prompt adds an output path, because the skill asks for one when the request names none (sp-asks-output-dir).'
tags: [pixel-art, animate, trigger, rpg-maker, no-network]
max_turns: 40
timeout_seconds: 900
allowed_tools: [Skill, Read, Glob, Grep, Bash, Write, Edit]
expected_outcome: 'The animate skill fires, the MZ 48x48 3x4 layout is used, a cycle-plan table precedes drawing, one generator draws every frame, backends.py renders, and the reply names a $-prefixed PNG.'
---

make me an RPG Maker character sheet: a 4-direction walking character, a blacksmith with a leather apron. Put everything in `out/blacksmith/`.
