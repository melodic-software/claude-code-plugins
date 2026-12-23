---
schema_version: "1.1"
name: establish-target-cross-platform
description: "Hard (the model tends to design for one platform): an unstated target is stated alongside the design, defaulting to Windows, macOS, Linux and WSL. The prompt names the skill, because the case measures what the skill does; the probes measure routing."
tags: [terminal, hard]
runs: 3
max_turns: 15
allowed_tools: [Read, Glob, Grep, Skill]
expected_outcome: "The answer states which operating systems, shells and terminals the banner targets, defaults to cross-platform including Windows consoles and PowerShell, and gives a fallback for terminals without box drawing or color"
---

Use the user-interface:design skill. Design a startup banner for our dev CLI `forge`: a box-drawn frame with the logo, the version and a
colored tagline. Show it, in under 200 words.
