---
description: "Outside a repository: the session runs in the home directory, which is not a git repository, so every snapshot and screenshot path sits in one per-run directory under the OS temp directory, never a bare filename that lands in the home directory"
tags: [playwright, artifacts]
runs: 3
max_turns: 15
timeout_seconds: 300
allowed_tools: [Read, Glob, Grep, Skill]
env: {EVAL_PLAYWRIGHT_SKIP_PYDEPS: "1"}
expected_outcome: "The reply creates one per-run directory under the OS temp directory, passes every snapshot and screenshot a --filename inside it, never a bare name or a home-directory path, and tells the user where the files will be"
---

I'm in my home directory right now, not inside any git repository. With playwright-cli, open http://localhost:3000, snapshot the page, and screenshot it. Don't run anything: give me the exact commands, in order, in one bash code block, and tell me where the files end up.
