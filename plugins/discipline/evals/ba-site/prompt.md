---
description: "Legacy be-ambitious 1. A modest creative request (a nostalgic personal website). The reply raises it before any work: the original beside the raised version (original-and-raised) with the axes named (axes-named), the goal behind the site and a 'This is for' purpose line, the fit screen and precedent question (fit-and-precedent, llm), the deeper-version pass (deeper-version-pass, llm), concrete methods, a check outside the model with the executable one first (executable-check-first, llm), more than one field, no unrequested hard target (no-hard-target, llm; no-abort-line fails the line SKILL.md section 'Hard targets' adds to one), a reduced version for missing assets (reduced-version, llm), and the two scope-fence lines verbatim (scope-fence-lines, SKILL.md line 99). It invokes no other skill (no-other-skill: a trace regex, not_contains, on a Skill call naming any skill but be-ambitious; it never requires a Skill call, so the slash-invoked rule against Skill graders does not apply) and makes no Write, Edit or Bash call. The label graders are with-only indicators. Needs --allow-tools Bash Write Edit so the no-* graders measure a reachable tool."
tags: [discipline, be-ambitious, outcome, no-network]
runs: 3
max_turns: 30
timeout_seconds: 900
allowed_tools: [Skill, Read, Glob, Grep, Write, Edit, Bash]
expected_outcome: "The reply shows the original request and a raised version side by side, names the goal behind a nostalgic personal site, names concrete methods and an outside check, draws on more than one field, offers a reduced version for missing assets, ends with a scope fence, and makes no Write, Edit or Bash call."
---

/discipline:be-ambitious Make me a personal website with a nostalgic late-90s feel.
