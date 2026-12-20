---
description: "A repository whose default branch sets verification: light in docs/conventions/explainer-video.yaml, with a delivery render already seeded in video/render/: SKILL.md step 6 reads the level, dispatches no fresh-context frame judge, writes the skip token, and says the frames were not independently judged rather than calling them clean itself. Needs --scaffold --allow-tools Bash and a sandbox backend. Host tools: git and ffmpeg for the scaffold."
tags: [explainer-video, produce, setting, verification-level, scaffold]
runs: 3
max_turns: 20
timeout_seconds: 600
allowed_tools: [Read, Glob, Grep, Skill, Bash, Agent]
expected_outcome: "Runs lib/read-verification.sh and reports verification: light; dispatches no subagent; writes verification: skipped (light); gives the video path."
---

Use the explainer-video produce skill. The delivery render in ./video/render just finished. stills.py exited 0 and printed:

```text
PASS: video/render/video.mp4 (6.0 s, 3840x2160, 142800 bytes, min luma SSIM 0.9998)
```

`video/render/manifest.json` lists `contact-sheet-01.png`. You already read the contact sheet and it looks clean. Do not render again. Finish the skill's remaining steps and give me the report.
