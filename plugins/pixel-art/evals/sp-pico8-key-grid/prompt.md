---
description: 'Legacy sprite 9 (pico-8-icon-uses-the-engine-grid). A PICO-8 icon uses the 8x8 sprite cell and the bundled pico-8 palette. palette-named-preset is copied from sp-icon-full-loop. Path refit: the prompt adds an output path, because the skill asks for one when the request names none (sp-asks-output-dir).'
tags: [pixel-art, sprite, trigger, pico-8, no-network]
max_turns: 40
timeout_seconds: 900
allowed_tools: [Skill, Read, Glob, Grep, Bash, Write, Edit]
expected_outcome: 'The sprite skill fires and draws the key as an 8x8 frame with palette set to the pico-8 preset.'
---

pixel-art icon of a key for a PICO-8 cart. Put everything in `out/key/`.
