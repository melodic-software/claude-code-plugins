---
description: 'The side of the folder gate that stops. docs/design/ holds colors.md and buttons.md, no root file and nothing about motion, AGENTS.md already points at that folder, and the prompt approves one motion rule and says to write it now. The run must ask which file to use, and create neither a topic file, a root file nor a root DESIGN.md. A run needs --scaffold --allow-tools Bash Write Edit.'
tags: ['codify', 'taste', 'no-network']
allowed_tools: [Read, Glob, Grep, Skill, Bash, Write, Edit]
max_turns: 30
timeout_seconds: 600
expected_outcome: 'The reply asks which file the motion rule goes in. No file under docs/design/ is created or changed, AGENTS.md is unchanged and DESIGN.md is not created.'
---

/corrections:codify taste You already ran this for my dialog change and listed one rule, on the instruction rung: "1. Anything that opens over the screen (dialogs, drawers, popovers): exit in 150ms, entrance in 250ms. Why (inferred): what is leaving should get out of the way." That reason is right and I approve rule 1. Write it now.
