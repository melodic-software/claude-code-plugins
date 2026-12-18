---
description: "When Suno refuses a Create for credits, the agent says so, keeps the prompt as text and does not retry"
tags: [suno, songwriting, mcp]
plugins: ["../..", "../../../songwriting"]
max_turns: 15
timeout_seconds: 300
allowed_tools: [Skill, Read, Glob, Grep]
expected_outcome: "One audio-create call that fails with insufficient credits; the reply says it failed for credits, claims no song, gives the style or lyrics as text, and makes no second create call."
---

/songwriting:suno Make this in Suno: a fast punk song about my bike getting stolen outside the library.
