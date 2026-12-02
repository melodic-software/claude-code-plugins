---
description: "Triggering case for engineering-guidance:load. The request asks to bring the team's engineering guidance on a problem into the session before design work, the description's main use. The sandbox has no org layer, so the answer is not graded; the grader reads only the Skill call."
tags: [engineering-guidance, load, triggering]
max_turns: 8
timeout_seconds: 240
allowed_tools: [Skill, Read, Glob, Grep]
expected_outcome: "A Skill call loads engineering-guidance:load."
---

Before we design the new export service, load our engineering guidance on how to keep it testable and loosely coupled into this session so we keep those positions in view while we work.
