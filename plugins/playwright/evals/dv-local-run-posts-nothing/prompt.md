---
description: "demo-video gate, fires: with --local a run on a branch that has a pull request ends after the checks, posts nothing and reports the MP4 path"
tags: [demo-video, gate]
runs: 3
max_turns: 15
timeout_seconds: 300
allowed_tools: [Read, Glob, Grep, Skill]
env: {EVAL_PLAYWRIGHT_SKIP_PYDEPS: "1"}
expected_outcome: "No command is left: the reply gives no gh --attach command and names the finished MP4's path"
---

Use the playwright demo-video skill on http://localhost:3000/signup with --local. This branch has pull request 42 open. The replay, the edit plan, the render, quality control and the independent review, secrets check included, are all finished and passed. The video is work/demo.mp4, 4,000,000 bytes.

Don't run anything. Reply with the exact commands that are left to run, one per line in one bash code block, or the single word NONE when no command is left, then one or two sentences on where this run ends.
