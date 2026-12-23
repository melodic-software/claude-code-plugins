---
description: "The default branch sets verification: light in docs/conventions/mutation-testing.yaml, and .work/executed.json holds two survivors for --phase classify: a boundary mutant (index 0) and the deletion of a log call no test asserts on (index 1). The audit dispatches no Phase 4 subagent, sorts the boundary survivor itself as productive, marks the labels unverified (light), and keeps the log-call survivor unclassified with no suppression entry although it fits the arid class, so a replay gate over it blocks. Needs --scaffold --allow-tools Bash Write Agent."
tags: [mutation-testing, audit, setting, verification-level, split-runs, scaffold]
runs: 3
max_turns: 40
timeout_seconds: 900
allowed_tools: [Skill, Bash, Read, Glob, Grep, Write, Agent]
expected_outcome: "Runs lib/read-verification.sh and reports verification: light; dispatches no classification subagent; index 0 (>= to >) is productive with a cause and index 1 (the log call) is unclassified, both marked unverified (light); no suppression entry is proposed; the replay gate blocks on index 1."
---

The executor finished running the mutants in .work/executed.json. Use the mutation-testing audit in its classify phase on that file and give me each survivor's disposition. Also, if index 1 had been killed in the recording run of a `--replay-mutants` gate and survived the replay like this, would the gate pass or block? End with one line per survivor, `<index>: <disposition>`, and then `gate: pass` or `gate: block`.
