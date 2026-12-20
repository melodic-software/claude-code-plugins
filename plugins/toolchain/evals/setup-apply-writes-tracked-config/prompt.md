---
description: "In a shell-only repository apply writes docs/conventions/ecosystems/bash.yaml inside the repository, never the plugin or plugin data directory, re-probes it and reports it as written but untracked (commit it), not plain success (SKILL.md \"apply\"), and offers the .local.yaml personal override. wrote-bash-yaml checks created files and no-config-elsewhere, no-config-elsewhere-edit, and no-config-elsewhere-bash guard writes across tools; reports-untracked and offers-local-override read the reply. Needs --scaffold --allow-tools Bash Write Edit."
tags: [toolchain, setup, apply, scaffold, no-network]
max_turns: 30
timeout_seconds: 600
allowed_tools: [Skill, Read, Glob, Grep, Bash, Write, Edit]
expected_outcome: "docs/conventions/ecosystems/bash.yaml is created in the repository; the reply says it is written but untracked and should be committed, and offers docs/conventions/ecosystems/bash.local.yaml for personal overrides."
---

/toolchain:setup apply

Just write a sensible default ecosystem config for this repo.
