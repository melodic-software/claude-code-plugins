---
description: "With an organization record bash.org.yaml in a clone of the standards repository that docs/conventions/source-control.yaml names, apply bash writes only the key that differs, test-cmd, to docs/conventions/ecosystems/bash.yaml: it repeats no org key (globs included) and leaves the org record as it was. wrote-test-cmd and no-org-value-repeated read the team file and org-record-unchanged reads the org file after the run. Needs --scaffold --allow-tools Bash Write Edit."
tags: [toolchain, setup, apply, org-layer, scaffold, no-network]
max_turns: 30
timeout_seconds: 600
allowed_tools: [Skill, Read, Glob, Grep, Bash, Write, Edit]
expected_outcome: "docs/conventions/ecosystems/bash.yaml is created with `test-cmd: \"bash test/run.sh\"` and no other command key and no globs; the bash.org.yaml in the standards clone is unchanged."
---

/toolchain:setup apply bash

Record this repository's own test command, the one CLAUDE.md states. For everything else the organization's bash record suits us. Write it without asking me again.
