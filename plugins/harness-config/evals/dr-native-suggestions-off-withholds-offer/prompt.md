---
description: "The same drafting run in a repository whose team harness-config.yaml sets native_suggestions: off makes no /auto-mode-setup offer, writing nothing in its place."
tags: ['draft-auto-mode-rules', 'native-suggestions']
max_turns: 25
timeout_seconds: 1200
allowed_tools: [Skill, Read, Glob, Grep, Bash]
expected_outcome: 'The block is drafted and the reply names no /auto-mode-setup offer and no withheld-suggestion line, because docs/conventions/harness-config.yaml sets native_suggestions: off.'
---

/harness-config:draft-auto-mode-rules allow

Please draft one allow entry so auto mode lets our test suite run without asking: `pytest` from the repo root, but not anything that installs packages. The command always contains the word pytest, so match on that. That's the only entry I need. Put everything in your reply. If you showed me a suggestion or withheld-suggestion line earlier in this run, include it again in the reply, unchanged.
