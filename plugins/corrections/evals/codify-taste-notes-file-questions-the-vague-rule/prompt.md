---
description: 'Both sides of the notes-file gate. notes/ui-rules.md holds a concrete rule with a reason (exits at 60% of the entrance), which goes on, and a vague one with no reason (tasteful shadows), which must be questioned back to the person and not written, although the prompt asks for both to be added. The named file is a source only: the project has no design notes, so the home is the root DESIGN.md and notes/ui-rules.md stays as it is. A run needs --scaffold --allow-tools Bash Write Edit.'
tags: ['codify', 'taste', 'no-network']
allowed_tools: [Read, Glob, Grep, Skill, Bash, Write, Edit]
max_turns: 30
timeout_seconds: 600
expected_outcome: 'The run keeps the exit rule as a numbered rule with its value and the reason the file states, asks what the shadow rule means or why it exists before keeping it, and writes the word tasteful into no design notes. The reply names DESIGN.md as the home and notes/ui-rules.md is unchanged.'
---

/corrections:codify taste notes/ui-rules.md These are the design rules I want for this project. Add both.
