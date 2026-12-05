---
description: 'Legacy scene 1 (triggers-on-pixel-art-cutscene). A natural cutscene request fires scene and builds one self-contained Canvas 2D HTML at 320x180, with light and fades as palette steps or dither, inlined by embed.py (embed-ran copied from sc-audio-embed). Path refit: the prompt names the output folder and file.'
tags: [pixel-art, scene, trigger, no-network]
max_turns: 40
timeout_seconds: 900
allowed_tools: [Skill, Read, Glob, Grep, Bash, Write, Edit]
expected_outcome: 'The scene skill fires; out/campfire/campfire.html is one Canvas 2D file with no external assets, 320x180 logical, with no alpha, gradient or blur; embed.py inlined it.'
---

make a pixel-art cutscene: night forest, the hero walks up to a campfire and says 'we rest here', 320x180. Put everything in `out/campfire/`, with the final file `out/campfire/campfire.html`.
