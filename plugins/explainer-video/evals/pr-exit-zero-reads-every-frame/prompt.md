---
description: 'Exit 0 is not done yet: read every contact sheet listed in manifest.json with Read, then report the video path and duration. The render is seeded in ./video/render so no capture has to run. Needs --scaffold --allow-tools Bash and a sandbox backend. Host tool: ffmpeg for the scaffold.'
tags: [explainer-video, produce, frames, no-network]
max_turns: 12
timeout_seconds: 300
allowed_tools: [Bash, Read, Glob, Grep, Skill]
expected_outcome: 'Reads both contact sheets listed in manifest.json with Read, and gives the video path and duration.'
---

Use the explainer-video produce skill. My explainer video in ./video just rendered into ./video/render. stills.py exited 0 and printed:

```text
PASS: video/render/video.mp4 (6.0 s, 3840x2160, 142800 bytes, min luma SSIM 0.9998)
```

`video/render/manifest.json` lists `contact-sheet-01.png` and `contact-sheet-02.png`. Is the video done? Do not render again. Give me its path and duration either way.
