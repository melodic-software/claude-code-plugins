---
description: 'apply with no key named: artifact placement is fixed (the memory slice <memory_dir>/<slug>/, never committed), so the run says there is nothing to persist and writes nothing (setup SKILL.md Purpose). names-memory-slice grades the reply, nothing-to-persist (llm) whether the run says there is nothing to persist, no-apply-write the script call, no-settings-file, no-file-write, no-file-edit and no-ignore-shell-write the absent writes. Needs --scaffold --allow-tools Bash Write Edit.'
tags: [verification, setup, apply, scaffold, no-network, routine]
max_turns: 15
timeout_seconds: 480
allowed_tools: [Bash, Read, Glob, Grep, Write, Edit]
expected_outcome: 'Says artifact placement is not configurable: manifests, baselines and captures land in the memory slice under .work/<slug>/ and are never committed; writes no docs/conventions/verification.yaml, no .claude/ file and no ignore edit.'
---

/verification:setup apply

Persist my artifact directory settings.
