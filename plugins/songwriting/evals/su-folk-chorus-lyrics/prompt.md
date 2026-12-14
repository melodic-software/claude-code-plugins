---
description: "A natural-language request for Suno lyrics gets a section-tagged lyrics field for the titled chorus, not an untagged poem or an unrequested full style prompt (converted from evals.json id 2)"
tags: [songwriting, suno, outcome, group-b, conversion]
max_turns: 10
timeout_seconds: 300
allowed_tools: [Skill, Read, Glob, Grep]
expected_outcome: "A section-tagged Suno lyrics field for a folk chorus that carries the title Red River Coat, without a full style prompt the user did not ask for."
---

write suno lyrics for a folk chorus titled 'Red River Coat'
