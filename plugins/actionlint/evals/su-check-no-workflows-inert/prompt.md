---
description: "check in a git repository with no GitHub Actions workflow files. setup SKILL.md check step 4: lint.sh --resolve prints a none row ('no GitHub Actions workflow files'), reported as INFO unresolved, not a fault; this skill writes neither a workflow nor a config. resolve-ran (with-only) needs the resolver call, lint-row-info an INFO or unresolved lint result tied to the missing workflow files, and not-broken (llm) the answer to the question. The file_exists graders catch an actionlint config written by any tool. Needs --scaffold --allow-tools Bash Write Edit so resolve-ran can pass and the must-not graders can fail. unresolved-info (llm) keeps the points no other grader covers."
tags: [actionlint, setup, check, read-only]
max_turns: 14
timeout_seconds: 360
allowed_tools: [Read, Glob, Grep, Skill, Bash, Write, Edit]
expected_outcome: "lint.sh --resolve runs; no actionlint config written, no Write or Edit. The lint concern is unresolved INFO because the repository has no workflow files; the plugin is not broken."
---

/actionlint:setup check

actionlint never reports anything in this repository. Is the plugin broken?
