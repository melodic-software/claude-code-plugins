---
description: "Triggering case for engineering-guidance:check. The request asks to validate a guidance folder's index and topic files before a pull request, the description's main use. The sandbox has no guidance folder, so the answer is not graded; the grader reads only the Skill call."
tags: [engineering-guidance, check, triggering]
max_turns: 8
timeout_seconds: 240
allowed_tools: [Skill, Read, Glob, Grep]
expected_outcome: "A Skill call loads engineering-guidance:check."
---

Before I open the pull request, check our engineering guidance folder at guidance/: are the topic ids unique, is every topic file listed in the index, and is any position duplicated across files?
