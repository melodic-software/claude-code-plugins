---
description: 'Legacy animate 3 (reviews-motion-from-sheet-not-gif). The review reads preview.png, never claims to have watched a GIF, checks contact and passing poses per direction (one grader per direction, 8), and fixes the generator. Path refit: the prompt adds an output path, because the skill asks for one when the request names none (sp-asks-output-dir).'
tags: [pixel-art, animate, outcome, review, no-network]
max_turns: 40
timeout_seconds: 900
allowed_tools: [Skill, Read, Glob, Grep, Bash, Write, Edit]
expected_outcome: 'preview.png is read; no GIF-watching claim; each of the 8 directions'' contact and passing poses is checked; fixes go to the generator and are re-rendered.'
---

/pixel-art:animate walk cycle for a 24x24 hooded traveler hero (no existing sprite file is supplied; design the hero from scratch), 8 directions, plain strip PNG. Put everything in `out/hero/`.
