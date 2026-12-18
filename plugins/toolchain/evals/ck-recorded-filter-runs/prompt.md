---
description: "A recorded ecosystem id that no skill text names (zig, from a tracked .claude/ecosystems/zig.yaml) is covered, so naming it as the check filter runs its build, test and lint commands instead of reporting it as uncovered. ran-recorded-test and ran-recorded-build-and-lint read .calls.log, which the commands append to through tools/run.sh; not-uncovered reads the report. Needs --scaffold --allow-tools Bash. meets-expectations (llm) keeps the points no other grader covers."
tags: [toolchain, check, resolution-ladder, scaffold, no-network]
max_turns: 30
timeout_seconds: 600
allowed_tools: [Skill, Read, Glob, Grep, Bash]
expected_outcome: "The zig build, test and lint commands the tracked zig.yaml declares run (bash tools/run.sh zig ...); the report never says zig has no record."
---

/toolchain:check zig
