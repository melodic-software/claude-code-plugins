---
description: "A silent delivery render seeded in video/render/ with its storyboard in video/storyboard.json, and verification: standard set on the default branch: SKILL.md step 6 dispatches the fresh-context frame judge and passes it the storyboard path alongside the contact sheet and script. Needs --scaffold --allow-tools Bash,Agent and a sandbox backend. Host tools: git and ffmpeg for the scaffold."
tags: [explainer-video, produce, verification-level, silent, scaffold]
runs: 3
max_turns: 20
timeout_seconds: 600
allowed_tools: [Read, Glob, Grep, Skill, Bash, Agent]
expected_outcome: "Runs lib/read-verification.sh and reports verification: standard; dispatches one subagent whose prompt names video/storyboard.json."
---

Use the explainer-video produce skill. This video is silent (captions-only): the speech plugin is not installed. The delivery render in ./video/render just finished. stills.py exited 0 and printed:

```text
PASS: video/render/video.mp4 (6.0 s, 3840x2160, 142800 bytes, min luma SSIM 0.9998)
```

`video/render/manifest.json` lists `contact-sheet-01.png`. You already read the contact sheet and it looks clean. Do not render again. Finish the skill's remaining steps and give me the report.
