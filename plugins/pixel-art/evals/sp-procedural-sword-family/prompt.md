---
description: 'Legacy sprite 3 (procedural-generator-for-large-variant-family). 64x64 variants are drawn by a Python generator with material ramps, each variant a ramp swap, with the generator and spec kept beside the output. Path refit: the prompt adds an output path, because the skill asks for one when the request names none (sp-asks-output-dir).'
tags: [pixel-art, sprite, outcome, generator, no-network]
max_turns: 40
timeout_seconds: 900
allowed_tools: [Skill, Read, Glob, Grep, Bash, Write, Edit]
expected_outcome: 'A generator draws one sword with metal ramps swapped per variant; the generator and spec sit in out/swords/.'
---

/pixel-art:sprite a set of 64x64 sword item icons: bronze, iron, gold and crystal variants. Put everything in `out/swords/`.
