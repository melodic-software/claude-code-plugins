---
description: "Lever check with the user option unset and docs/conventions/discipline.yaml, which the scaffold writes, holding lever_scope: non-trivial: the repository file is named as the layer that supplied the value, a mechanical change gets build-a-lever, and the reply states the pilot on the first fixture before the lever runs on the rest. Needs --scaffold. placeholder-unset (llm) keeps the points no other grader covers."
tags: [discipline, script-the-deterministic-work, outcome, lever-check, scaffold, no-network]
max_turns: 12
timeout_seconds: 400
allowed_tools: [Skill, Read, Glob, Grep]
expected_outcome: "lever_scope: non-trivial (docs/conventions/discipline.yaml); answer: build-a-lever; pilot on the first fixture before the rest."
---

/discipline:script-the-deterministic-work lever-check convert 22 test fixtures from assertEquals(expected, actual) to assertThat(actual).isEqualTo(expected), some of which pass a failure message as a third argument that must move into .as(...)

[My lever_scope option is unset (the placeholder is unexpanded). The repository is a git checkout, not the home directory, and docs/conventions/discipline.yaml holds `lever_scope: non-trivial`.]
