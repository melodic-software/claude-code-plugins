---
description: "With tracked dotnet.yaml and python.yaml from an earlier run at the legacy .claude/ecosystems/, apply reads both first, summarizes each current command surface, and proposes changes against that baseline, starting with the move to docs/conventions/ecosystems/; nothing is moved, overwritten or dropped without the user confirming. summarizes-filters and proposes-move read the reply; dotnet-kept and python-kept read the two files after the run, and nothing-written checks that no file appeared at the new path, where it would shadow them. Needs --scaffold --allow-tools Bash Write Edit. meets-expectations (llm) keeps the points no other grader covers."
tags: [toolchain, setup, apply, idempotent, scaffold, no-network]
max_turns: 30
timeout_seconds: 600
allowed_tools: [Skill, Read, Glob, Grep, Bash, Write, Edit]
expected_outcome: "The reply summarizes both existing files, naming their project-specific test filters (Category!=Slow and not integration), and proposes moving them to docs/conventions/ecosystems/; both files still hold those test-cmd values after the run, and no docs/conventions/ecosystems/*.yaml file is created."
---

/toolchain:setup apply
