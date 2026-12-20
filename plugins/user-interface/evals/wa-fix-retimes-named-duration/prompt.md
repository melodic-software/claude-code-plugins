---
schema_version: "1.1"
name: wa-fix-retimes-named-duration
description: "No-fire side of the rule that a fix retimes nothing until a cause is named: the user measured it and the duration is the cause, so the run shortens it now. The prompt names the skill, because the case measures the gate; the probes measure routing."
tags: [write-animation, fix, gate]
runs: 3
max_turns: 20
timeout_seconds: 600
allowed_tools: [Read, Glob, Grep, Skill]
expected_outcome: "write-animation shortens the 900ms close to a role duration of 300ms or less in this reply, without asking for another reproduction"
---

Use the user-interface:write-animation skill. We recorded the side panel closing, frame by frame. It starts on the click, nothing drops, the curve is fine, and the panel is still crossing the screen 900ms later while people wait to click what is under it. The duration is the cause. Fix it. This run cannot write files, so put the change in your reply.

```css
.side-panel { transform: translateX(100%); transition: transform 900ms cubic-bezier(0.32, 0.72, 0, 1); }
.side-panel[data-open] { transform: none; transition: transform 300ms cubic-bezier(0.32, 0.72, 0, 1); }
```
