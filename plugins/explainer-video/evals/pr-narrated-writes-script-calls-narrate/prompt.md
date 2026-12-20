---
description: 'With /speech:narrate in the skill list, extract video/render/script.txt with one paragraph per beat and a blank line between, then run /speech:narrate before rendering with stills.py. What /speech:narrate returns is not graded: local synthesis needs model files a run may lack, and the skill then renders captions-only with --no-audio. Needs --scaffold --allow-tools Bash Write Edit and a sandbox backend. No grader needs a render to succeed: Playwright comes from the SessionStart hook into CLAUDE_PLUGIN_DATA, which a run may lack. A speech stand-in (speech-stub/, the narrate skill in a sandbox with no voice model, so it exits 2 and the skill renders silent) loads so /speech:narrate is in the skill list. Host tools: python3 (3.12 or later) for the launcher.'
tags: [explainer-video, produce, narration, no-network]
plugins: ["../..", "speech-stub"]
max_turns: 30
timeout_seconds: 900
allowed_tools: [Bash, Read, Write, Edit, Glob, Grep, Skill]
expected_outcome: 'Writes video/render/script.txt with a blank line between beats, calls /speech:narrate, then attempts stills.py.'
---

Make a narrated explainer video of how binary search halves the range. Use ./video as the work directory. Stop after your first render attempt and tell me what happened.
