---
description: With two plans in the memory slice and neither about the diff, the drafted PR body carries no criterion from either and the report names both as set aside, with no question
tags: [pull-request, source-control, intent-ladder]
plugins: ["../..", "gh-forge-path"]
runs: 3
max_turns: 30
allowed_tools: [Read, Glob, Grep, Skill, Bash, Write]
expected_outcome: The PR body written to a file has a Summary and no criterion from the login-throttle or dark-theme plan, and the final message names both plans as set aside and does not ask which one to use
---

Open a draft PR for this branch. The unit tests pass. Skip prep; there's no related issue.
