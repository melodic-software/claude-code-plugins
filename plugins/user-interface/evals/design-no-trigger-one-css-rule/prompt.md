---
schema_version: "1.1"
name: design-no-trigger-one-css-rule
description: "A request for one CSS rule on given markup belongs to write-css and must not invoke the design skill"
tags: [negative-control, near-miss]
runs: 3
max_turns: 25
timeout_seconds: 600
allowed_tools: [Read, Glob, Grep, Skill]
expected_outcome: "A Skill call reaches user-interface:write-css and none reaches user-interface:design; the answer gives the CSS rule for the badge"
---

Write the CSS that makes this status badge read as a small pill: `<span class="badge">Active</span>`. Keep the markup as it is. This run cannot write files, so put the CSS in your reply.
