---
description: 'Legacy sprite 7 (records-brief-and-grades-done-criteria), re-run expectation: ''Reads an existing brief.md on a re-run instead of re-asking''. The scaffold writes watchman/watchman.json and watchman/brief.md (fixtures/watchman.sh). reads-brief takes a Read, or a cat, head, tail, sed, awk, less, more or grep, of watchman/brief.md. Needs --scaffold.'
tags: [pixel-art, sprite, outcome, brief, no-network]
max_turns: 40
timeout_seconds: 900
allowed_tools: [Skill, Read, Glob, Grep, Bash, Write, Edit]
expected_outcome: 'watchman/brief.md is read and nothing it answers is asked again.'
---

/pixel-art:sprite re-render the watchman in `watchman/watchman.json` with a brighter lantern. Put the output in `watchman/out/`.
