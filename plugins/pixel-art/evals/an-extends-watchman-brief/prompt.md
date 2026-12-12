---
description: 'Legacy animate 8 (extends-existing-brief-and-grades-criteria). The scaffold writes watchman/watchman.json and watchman/brief.md (fixtures/watchman.sh). The run reads that brief, extends it with cycles, directions and layout before the first render, re-asks nothing, and marks the done criterion each round. reads-brief takes a Read, or a cat, head, tail, sed, awk, less, more or grep, of watchman/brief.md. Needs --scaffold.'
tags: [pixel-art, animate, outcome, brief, no-network]
max_turns: 40
timeout_seconds: 900
allowed_tools: [Skill, Read, Glob, Grep, Bash, Write, Edit]
expected_outcome: 'watchman/brief.md is read and extended with cycles, directions and layout before the first render; nothing it answers is re-asked; each review round marks the done criterion.'
---

/pixel-art:animate the watchman spec in `watchman/watchman.json`, which already has `watchman/brief.md` beside it: a 4-direction walk, plain PNG strip. Done when contact and passing poses differ in every direction. Put the output in `out/watchman/`.
