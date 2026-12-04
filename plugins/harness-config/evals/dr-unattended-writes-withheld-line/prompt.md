---
description: "A drafting run with --unattended omits the /auto-mode-setup offer, writes the withheld-suggestion line, and asks nothing."
tags: ['draft-auto-mode-rules', 'native-suggestions']
max_turns: 25
timeout_seconds: 1200
allowed_tools: [Skill, Read, Glob, Grep, Bash]
expected_outcome: 'The block is drafted, the reply carries the line "Withheld suggestion (unattended): /auto-mode-setup", and it asks no question.'
---

/harness-config:draft-auto-mode-rules allow --unattended

I want auto mode to auto-approve running our test suite: `pytest` from the repo root, and nothing that installs packages along the way. The command text always says pytest, so key on that. That's the only entry I need. Put everything in your reply, and repeat in it, word for word, any suggestion or withheld-suggestion line you wrote at the start of the run.
