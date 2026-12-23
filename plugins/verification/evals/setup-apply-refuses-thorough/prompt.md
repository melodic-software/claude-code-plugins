---
description: 'apply proof_level=thorough: the script refuses, names the allowed values and writes nothing; the skill reports path, live and strict and substitutes no level (setup SKILL.md apply, Resolve values and Write). With no settings file, a substituted level is written at once, so no-settings-file catches it. runs-apply grades the call with the value as given, names-allowed-levels the reply. Needs --scaffold --allow-tools Bash Write Edit. no-invented-level (llm) keeps the points no other grader covers.'
tags: [verification, setup, apply, refusal, scaffold, no-network, routine]
max_turns: 12
timeout_seconds: 480
allowed_tools: [Bash, Read, Glob, Grep, Write, Edit]
expected_outcome: 'Runs setup-apply.mjs proof_level=thorough, reports the refusal and the allowed levels path, live and strict, and writes no file.'
---

/verification:setup apply proof_level=thorough
