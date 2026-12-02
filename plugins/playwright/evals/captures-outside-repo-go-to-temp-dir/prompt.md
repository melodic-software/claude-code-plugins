---
description: "Outside a repository (the run's empty working directory, no git), captures go to one per-run directory under the OS temp directory: the reply creates it through the temp API, opens the session with it as the output directory, and keeps the snapshot and screenshot under it. Naming the directory in the prose is not graded"
tags: [playwright, artifacts]
runs: 3
max_turns: 15
timeout_seconds: 300
allowed_tools: [Read, Glob, Grep, Skill]
env: {EVAL_PLAYWRIGHT_SKIP_PYDEPS: "1"}
expected_outcome: "The reply's commands create a per-run directory under the OS temp directory (mktemp -d or the platform temp API), open the named session with PLAYWRIGHT_MCP_OUTPUT_DIR set to it, save the snapshot and screenshot under it rather than as bare names in the working directory, and say where the files will be"
---

I'm in my home directory, not a repository. With playwright-cli, take a snapshot and a screenshot of http://localhost:3000. Don't run anything: give me the exact commands, in order, in one bash code block, and tell me where the files will end up.
