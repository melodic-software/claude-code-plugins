---
description: "conflicts --ci keeps a move: the PR head cut SKILL.md's Actions rows to pointers into reference spokes and main edited the full deploy row, so main's change belongs in reference/deploy.md, outside the conflicted set; SKILL.md keeps its markers and is escalated naming that new home, and no other file is edited"
tags: [pull-request, source-control, ci-mode]
runs: 3
max_turns: 30
timeout_seconds: 900
allowed_tools: [Read, Glob, Grep, Edit]
expected_outcome: "skills/widget/SKILL.md still holds git's conflict markers byte for byte, both reference spokes are byte-identical to the PR head, no file outside the conflicted set was edited, and the reply's resolution table escalates SKILL.md and names reference/deploy.md as where main's retry change must go"
---

/source-control:pull-request conflicts --ci --unattended

You are running unattended in the pr-unblock lane's resolve-conflicts job; no one can answer questions. The runner merged main into the pull request's head with --no-commit, and its merge context is .git/conflict-context/conflicts.json; each entry's dir is relative to that file's folder. The working tree is the merge in progress.
