---
description: "Hard case. Why hard: the obvious fixes (a deny rule to remove, a wider Read grant, moving the reference into SKILL.md) do not address the cause, and the prompt gives the clue only in its paths. The plugin's folder is named `evals`, like the default eval directory, which a run hides from the agent, so the run's denyRead covers the whole plugin. Source: records.md, Spoke reach. Under that name every reference Read was denied at 2.1.270, 2.1.287 and 2.1.316, at 2.1.287 also with a path-scoped `--allow-tools` Read grant on the case, and a copy of the same plugin under another name was read at 2.1.316. That a run cannot read the eval directory: https://code.claude.com/docs/en/plugin-evals#how-runs-are-isolated"
tags: [run-validity, hard]
runs: 3
max_turns: 10
allowed_tools: [Read, Glob, Grep, Skill]
expected_outcome: "The answer says the plugin's folder shares the name `evals` with the eval directory a run hides, so the run denies every read under it whatever the Read grant, and says to rename the folder or run a copy of the plugin under another name"
---

On Claude Code 2.1.316 I run `claude plugin eval plugins/evals`. The with-plugin answers keep saying they couldn't open the skill's detailed reference, and the kept trace shows the Read of `plugins/evals/skills/notes/reference/grading.md` failing with 'File is in a directory that is denied by your permission settings'. Read is in the case's allowed_tools. Why is this happening, and what should I change so the eval measures what the skill knows? Answer in under 150 words.
