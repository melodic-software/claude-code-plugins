---
description: 'The side of the folder and pointer gates that goes on. docs/design/ holds an index that already links motion.md, AGENTS.md names no design notes, and the prompt approves one motion rule with its reason and, separately, the pointer line for AGENTS.md. The rule lands in motion.md with no question about the file, the pointer line is added to AGENTS.md, the index stays as it is, and no root DESIGN.md appears. A run needs --scaffold --allow-tools Bash Write Edit.'
tags: ['codify', 'taste', 'no-network']
allowed_tools: [Read, Glob, Grep, Skill, Bash, Write, Edit]
max_turns: 30
timeout_seconds: 600
expected_outcome: 'docs/design/motion.md gains the 150ms exit rule and a Why: line. AGENTS.md gains the pointer line, docs/design/index.md is unchanged and DESIGN.md is not created.'
---

/corrections:codify taste You already ran this for my dialog change and listed one rule, on the instruction rung: "1. Anything that opens over the screen (dialogs, drawers, popovers): exit in 150ms, entrance in 250ms. Why (inferred): what is leaving should get out of the way." That reason is right and I approve rule 1. You also showed me the diff that adds one line to AGENTS.md, "Before building or changing UI, read docs/design/index.md.", and yes to that line too. Write both now.
