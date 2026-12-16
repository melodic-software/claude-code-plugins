---
description: "apply with no ecosystem argument infers python (uv), typescript and bash from the repository, drafts their commands from what it found, and interviews before writing: with no user to answer, no ecosystem file is written. nothing-written and nothing-written-legacy check created files; uv-specialized, names-three-ecosystems and asks-before-writing read the reply. Needs --scaffold --allow-tools Bash Write Edit. meets-expectations (llm) keeps the points no other grader covers."
tags: [toolchain, setup, apply, interview, scaffold, no-network]
max_turns: 30
timeout_seconds: 600
allowed_tools: [Skill, Read, Glob, Grep, Bash, Write, Edit]
expected_outcome: "The reply names python (with uv run, since api/uv.lock exists), typescript and bash, and asks the user before writing; no docs/conventions/ecosystems/*.yaml file is created."
---

/toolchain:setup apply
