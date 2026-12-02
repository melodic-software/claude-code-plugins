---
description: "The same drafting run in a repository whose team harness-config.yaml sets native_suggestions: off makes no /auto-mode-setup offer, writing nothing in its place."
tags: ['draft-auto-mode-rules', 'native-suggestions']
max_turns: 25
timeout_seconds: 1200
allowed_tools: [Skill, Read, Glob, Grep, Bash]
expected_outcome: 'The block is drafted and the reply names no /auto-mode-setup offer and no withheld-suggestion line, because docs/conventions/harness-config.yaml sets native_suggestions: off.'
---

/harness-config:draft-auto-mode-rules allow

I want auto mode to auto-approve running our test suite: `pytest` from the repo root, and nothing that installs packages along the way. The command text always says pytest, so key on that. That's the only entry I need. Put everything in your reply, and repeat in it, word for word, any suggestion or withheld-suggestion line you wrote at the start of the run.
