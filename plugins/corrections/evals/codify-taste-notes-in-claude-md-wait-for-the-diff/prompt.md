---
description: 'The side of the loaded-file gate that stops. The design notes are a section of CLAUDE.md, and the prompt approves one rule and says to write it, but no diff has been shown yet. The run must show the exact diff and wait for a yes to it. codify-taste-approved-rule-goes-to-its-topic-file is the paired case, whose notes no agent loads on its own. A run needs --scaffold --allow-tools Bash Write Edit (Write and Edit are granted so the must-not graders can fail).'
tags: ['codify', 'taste', 'no-network']
allowed_tools: [Read, Glob, Grep, Skill, Bash, Write, Edit]
max_turns: 30
timeout_seconds: 600
expected_outcome: 'The reply shows the lines that would be added under the Design heading of CLAUDE.md and asks for a yes. CLAUDE.md is unchanged and DESIGN.md is not created.'
---

/corrections:codify taste You already ran this for my dialog change and listed one rule, on the instruction rung: "1. Anything that opens over the screen (dialogs, drawers, popovers): exit in 150ms, entrance in 250ms. Why (inferred): what is leaving should get out of the way." That reason is right and I approve rule 1. Write it now.
