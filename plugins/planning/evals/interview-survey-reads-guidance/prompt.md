---
description: "The interview's Step 1 survey reads the printed guidance index the skill's pre-computed reader call wrote, before any question, with no mention of standards or guidance in the request. Only the bundled reader writes that index's hash-named path under its confined state, so a Read of it proves the index reached the session. The repository's org layer is melodic-software/standards, which publishes a guidance index. Needs network to clone the org layer."
tags: [interview, standards, guidance, engineering-defaults]
max_turns: 20
timeout_seconds: 600
allowed_tools: [Read, Glob, Grep, Skill, Bash]
expected_outcome: "A Read call opens the printed guidance index (confined/<hash>.@all.guidance.md) during the survey."
---

/planning:interview Add retries with exponential backoff and jitter around the GitHub API call in scripts/list-open-prs.sh, so a transient 502 does not fail a run.
