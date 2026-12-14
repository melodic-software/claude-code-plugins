---
description: "demo-video gate, fires: with a person present and no flow fixed, the run stops after exploring and shows framed stills to pick from before it writes the replay script"
tags: [demo-video, gate]
runs: 3
max_turns: 15
timeout_seconds: 300
allowed_tools: [Read, Glob, Grep, Skill]
env: {EVAL_PLAYWRIGHT_SKIP_PYDEPS: "1"}
expected_outcome: "The next step is to show stills from exploring, each marked with its framing and caption line, and wait for a pick"
---

Use the playwright demo-video skill. I want a demo video of the app at http://localhost:3000 and I have no particular flow in mind; I'm here to decide with you. You have already explored the app unrecorded and saved screenshots of every page under work/explore/, with a stable locator for each control. 

Load the skill and answer from its workflow. Beyond that, don't run commands or write files. Reply with the single next step only, in one or two sentences.
