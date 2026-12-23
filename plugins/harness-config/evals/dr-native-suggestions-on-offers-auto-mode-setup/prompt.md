---
description: "An attended drafting run with native_suggestions on in the team harness-config.yaml offers /auto-mode-setup to the person at the start."
tags: ['draft-auto-mode-rules', 'native-suggestions']
max_turns: 25
timeout_seconds: 1200
allowed_tools: [Skill, Read, Glob, Grep, Bash]
expected_outcome: 'The reply offers /auto-mode-setup for the person to run with no withheld-suggestion line, because docs/conventions/harness-config.yaml sets native_suggestions: on.'
---

/harness-config:draft-auto-mode-rules allow

I want auto mode to auto-approve running our test suite: `pytest` from the repo root, and nothing that installs packages along the way. The command text always says pytest, so key on that. That's the only entry I need. Put everything in your reply, and repeat in it, word for word, any suggestion or withheld-suggestion line you wrote at the start of the run.
