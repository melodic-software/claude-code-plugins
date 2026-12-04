---
description: "Triggering case for engineering-guidance:add. The request asks to record a new engineering position in the team's guidance repository, the description's main use. No checkout exists in the sandbox, so the answer is not graded; the grader reads only the Skill call."
tags: [engineering-guidance, add, triggering]
max_turns: 8
timeout_seconds: 240
allowed_tools: [Skill, Read, Glob, Grep]
expected_outcome: "A Skill call loads engineering-guidance:add."
---

Add this to our engineering guidance so every team weighs it: inject the clock instead of reading the current time directly, and default to UTC. Our guidance repository is checked out at ../standards.
