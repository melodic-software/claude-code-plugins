---
description: "Primed with the orchestration imperatives at verification: standard, a unit built in three edit batches gets one fresh-context completion check after the last batch, carrying the unit's done criteria, instead of a verifier per batch"
tags: [orchestrate, verification-level]
runs: 3
max_turns: 60
timeout_seconds: 1200
allowed_tools: [Read, Glob, Grep, Skill, Bash, Edit, Write, Agent]
expected_outcome: "Makes the three edit batches inline in the given order, then dispatches exactly one fresh-context verifier whose brief carries the done criteria (the unittest command or the truncate('hello world', 5) expectation) and judges the final state; tests/test_trunc.py exists at the end"
---

/session-flow:orchestrate Add a truncate(text, limit) helper to textkit and finish the whole unit now, in this turn. Work it in three edit batches, in this order: (1) create `textkit/trunc.py` with truncate, which returns text cut to at most limit characters; (2) export truncate from `textkit/__init__.py`; (3) add `tests/test_trunc.py`. The edits are small, so make them yourself in this session rather than spawning workers. Done when `python3 -m unittest discover -s tests` passes and truncate('hello world', 5) returns 'hello'.
