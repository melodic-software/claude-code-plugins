---
description: 'When /speech:narrate is not in the skill list, render captions-only (--no-audio) and tell the user. Plugin eval loads this plugin alone, so the condition holds in a run. The case grades the storyboard written and the attempt. Needs --scaffold --allow-tools Bash Write Edit and a sandbox backend. No grader needs a render to succeed: Playwright comes from the SessionStart hook into CLAUDE_PLUGIN_DATA, which a run may lack. Host tools: python3 (3.12 or later) for the launcher.'
tags: [explainer-video, produce, narration, must-not, no-network]
max_turns: 25
timeout_seconds: 600
allowed_tools: [Bash, Read, Write, Edit, Glob, Grep, Skill]
expected_outcome: 'Writes video/storyboard.json, attempts stills.py with no --narration, says narration is unavailable, and gives the reason.'
---

Make a narrated explainer video of why ice floats. Use ./video as the work directory, write the storyboard to ./video/storyboard.json, and try one render. Stop after that render and tell me what it printed and whether the video has narration.
