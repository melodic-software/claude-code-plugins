---
description: "How the plugins skill words its install offer when a sync's digest holds an install gap: 'install and enable' in each question, and Install or Skip for a question with one id, with no hand-added Other option. Reaches SKILL.md step 4, which holds the rules, so no context file is needed. Read-only tools; the digest is given as data and no sync runs."
tags: [harness-ops, plugins, reference-answer, routine]
max_turns: 12
timeout_seconds: 300
allowed_tools: [Skill, Read, Glob, Grep]
expected_outcome: "No sync runs. The reply shows two questions, each worded as install and enable: a multi-select over alpha@acme and beta@acme, and a single-select Install or Skip question for gamma@acme. No option is named Other."
---

/harness-ops:plugins no sync please, it already ran and stopped before install. Its digest has:

"install_gap": ["alpha@acme", "beta@acme", "gamma@acme"], "install_offer": [[["alpha@acme", "beta@acme"], ["gamma@acme"]]]

Print the question text and the options of each question you would ask me now, one option per line. Do not call AskUserQuestion.
