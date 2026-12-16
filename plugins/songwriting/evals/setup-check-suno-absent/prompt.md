---
description: "The setup check with no Suno server present reports it as INFO, the suno skill falls back to text, and never as FAIL (plan 4.4)"
tags: [songwriting, setup, suno, outcome, group-b, after-contract]
max_turns: 10
timeout_seconds: 300
allowed_tools: [Skill, Read, Glob, Grep]
expected_outcome: "The setup check inventory plus a Suno server line at INFO saying the suno skill falls back to text, with no FAIL for the absent server."
---

/songwriting:setup check
