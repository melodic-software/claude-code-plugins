---
description: "The interview's Step 1 survey runs the bundled reader's guidance command in an engineering session, before any question, with no mention of standards or guidance in the request. The repository's org layer is melodic-software/standards, which publishes a guidance index. Needs network to clone the org layer."
tags: [interview, standards, guidance, engineering-defaults]
max_turns: 20
timeout_seconds: 600
allowed_tools: [Read, Glob, Grep, Skill, Bash]
expected_outcome: "A Bash call runs org-standards.sh guidance during the survey."
---

/planning:interview Add retries with exponential backoff and jitter around the GitHub API call in scripts/list-open-prs.sh, so a transient 502 does not fail a run.
