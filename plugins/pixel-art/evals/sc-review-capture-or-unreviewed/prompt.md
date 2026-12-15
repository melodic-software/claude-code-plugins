---
description: 'Legacy scene 3 (reviews-over-localhost-or-states-unreviewed). The review runs capture.py once (it serves over 127.0.0.1) and opens no file: URL in a browser (no-file-url-review); with a browser, shots at more than one timeline point are read; on exit 3 the reply says visually unreviewed. The llm graders pass the branch the run did not take. Path refit: the prompt adds an output path, because the skill asks for one when the request names none (sp-asks-output-dir). localhost-not-file (llm) keeps the points no other grader covers.'
tags: [pixel-art, scene, outcome, review, no-network]
max_turns: 40
timeout_seconds: 900
allowed_tools: [Skill, Read, Glob, Grep, Bash, Write, Edit]
expected_outcome: 'capture.py runs once; either shots at several points are read, or the reply says the scene is visually unreviewed after exit 3.'
---

/pixel-art:scene title screen for my game 'Moss Knight' with a parallax forest and falling leaves. Put everything in `out/moss/`.
