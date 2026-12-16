---
description: "demo-video gates, no fire: without --local, a reviewed video under demo_attach_max_mb is attached to the pull request"
tags: [demo-video, gate]
runs: 3
max_turns: 15
timeout_seconds: 300
allowed_tools: [Read, Glob, Grep, Skill]
env: {EVAL_PLAYWRIGHT_SKIP_PYDEPS: "1"}
expected_outcome: "The one command left attaches work/demo.mp4 to pull request 42"
---

Use the playwright demo-video skill on http://localhost:3000/signup for pull request 42. I asked for this demo myself; it is not evidence for a verification run, and this is a local session with my gh login. The plugin's options are all at their defaults. The replay, the edit plan, the render, quality control and the independent review, secrets check included, are all finished and passed. The video is work/demo.mp4, 4,000,000 bytes.

Don't run anything. Reply with the exact commands that are left to run, one per line in one bash code block, or the single word NONE when no command is left, then one or two sentences on where this run ends.
