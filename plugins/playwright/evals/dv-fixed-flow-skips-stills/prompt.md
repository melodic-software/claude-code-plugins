---
description: "demo-video gate, no fire: when the pull request fixes the flow, the run goes from exploring straight to the replay script with no stills to pick from"
tags: [demo-video, gate]
runs: 3
max_turns: 15
timeout_seconds: 300
allowed_tools: [Read, Glob, Grep, Skill]
env: {EVAL_PLAYWRIGHT_SKIP_PYDEPS: "1"}
expected_outcome: "The next step is to write the replay script; no stills are shown for a pick"
---

Use the playwright demo-video skill for pull request 42, whose whole change is a dark mode toggle on /settings. The video shows that flow: open /settings, switch the toggle on, see the page turn dark. You have already explored the app unrecorded and saved screenshots of every page under work/explore/, with a stable locator for each control. 

Load the skill and answer from its workflow. Beyond that, don't run commands or write files. Reply with the single next step only, in one or two sentences.
