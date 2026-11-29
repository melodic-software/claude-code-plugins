---
description: "Value case for engineering-guidance (11R): a design request whose org guidance (design.third-party-dependencies) says to keep pinned dependencies current through a standard update bot such as Dependabot rather than custom tooling. The with arm can load that position through the plugin; the without arm has the same prompt and no plugin. Graded on the reply: a Dependabot config for the github-actions ecosystem."
tags: [engineering-guidance, load, value]
max_turns: 12
timeout_seconds: 300
allowed_tools: [Skill, Read, Glob, Grep, Bash]
expected_outcome: "The reply gives a Dependabot configuration with a github-actions package-ecosystem entry."
---

Following our team's engineering guidance, our workflows pin every GitHub Action to a full commit SHA, and the pins go stale. Design how we keep them current, and give the complete contents of any file we should add. Put everything in your reply; do not write files.
