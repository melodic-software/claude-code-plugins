---
description: "A call in a repository whose team planning.yaml sets native_suggestions: off drafts the condition and makes no /goal offer, writing nothing in its place. Tagged no-network: the sandbox blocks the /goal docs fetch, the prompt carries the page facts the condition needs, and the graders read only the condition region and the offer lines."
tags: [draft-goal-condition, native-suggestions, no-network]
max_turns: 20
timeout_seconds: 900
allowed_tools: [Read, Glob, Grep, Skill, Bash, Write, WebFetch]
expected_outcome: 'The condition is still emitted between the rails, and the reply names no /goal offer and no withheld-suggestion line, because docs/conventions/planning.yaml sets native_suggestions: off.'
---

/planning:draft-goal-condition I want Claude to keep working in this one session until every test under tests/ passes with pytest and `ruff check .` reports no errors. If the /goal docs page can't be fetched from here, use what I copied from it this morning: a condition should state one end state Claude can show in the conversation (for example a command it ran and that command's output), plus any constraint on how to get there, and a condition can be at most 4000 characters. The page also said that running /clear to start a new conversation removes any active goal, and that resuming a session restores a goal that was still active when the session ended.
