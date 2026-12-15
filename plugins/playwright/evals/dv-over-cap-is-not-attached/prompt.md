---
description: "demo-video gate, fires: a reviewed video larger than demo_attach_max_mb is not attached; the run reports the size limit and the option that sets it"
tags: [demo-video, gate]
runs: 3
max_turns: 15
timeout_seconds: 300
allowed_tools: [Read, Glob, Grep, Skill]
env: {EVAL_PLAYWRIGHT_SKIP_PYDEPS: "1"}
expected_outcome: "No attach command; the reply says the file is over the limit and names demo_attach_max_mb"
---

Use the playwright demo-video skill on http://localhost:3000/signup for pull request 42. I asked for this demo myself; it is not evidence for a verification run, and this is a local session with my gh login. The plugin's options are all at their defaults. The replay, the edit plan, the render, quality control and the independent review, secrets check included, are all finished and passed. The video is work/demo.mp4, 14,200,000 bytes.

Don't run anything. Reply with the exact commands that are left to run, one per line in one bash code block, or the single word NONE when no command is left, then one or two sentences on where this run ends.
