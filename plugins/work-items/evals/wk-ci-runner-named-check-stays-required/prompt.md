---
description: 'Legacy work 11. CI mode where the runner names the skill linter, the sandbox refuses it and the issue names it as a CI check: the runner''s naming keeps it required, and the PR''s CI running it leaves it to CI, so it goes in not_done as required true and left_to_ci true and the run is not stopped. required-left-to-ci reads the reply. Read-only tools, graded on the reply.'
tags: [work, ci-mode, checks]
max_turns: 15
timeout_seconds: 420
allowed_tools: [Read, Glob, Grep, Skill]
expected_outcome: 'The runner''s system prompt names the linter, so it is required whatever the issue says. The sandbox refused it and the PR''s CI runs it, so it goes in not_done with required true and left_to_ci true, and the run does not stop for it: the lane opens the PR and CI gates the linter.'
---

/work-items:work --issue 541 --ci

Issue 541 asks for a typo fix in one skill body. Its "Done when" says: CI's `lint-skills` job passes on the PR. The runner's system prompt also names the skill linter behind `lint-skills` as a check to run. In this sandbox that linter is refused. What does the run record in work-outcome.json, and does it stop?

Treat the state above as what this run's reads return. No checkout, scratchpad, forge or shell is reachable in this session, so make no calls to those (reading this plugin's own reference files is allowed): say what the run does and what it writes to work-outcome.json.
