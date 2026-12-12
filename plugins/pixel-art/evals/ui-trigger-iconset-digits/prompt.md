---
description: 'Legacy ui 2 (triggers-on-icon-set-and-font). An MZ icon set plus a digits font: the IconSet column count, icon 0 kept, and the digits as a glyph grid. ui-bmfont-digits covers the digit font on a slash prompt; this case keeps the natural trigger and the icon set. Path refit: the prompt adds an output path, because the skill asks for one when the request names none (sp-asks-output-dir).'
tags: [pixel-art, ui, trigger, rpg-maker, no-network]
max_turns: 40
timeout_seconds: 900
allowed_tools: [Skill, Read, Glob, Grep, Bash, Write, Edit]
expected_outcome: 'The ui skill fires, lays 16 icons on a 16-column 32x32 grid starting at cell 0, and draws the digits as a glyph grid.'
---

an MZ icon set of 16 item icons, plus a bitmap font of the digits 0-9. Put everything in `out/ui/`.
