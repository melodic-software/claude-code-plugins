---
description: "No-fire side of the report-only draft rule that distill's corpus skill template (context/templates.md \"Corpus skill SKILL.md\") writes into a generated skill: the user asks for a rewrite, so the same run that writes the corpus skill also changes the draft. Pair: distill-corpus-draft-review-reports."
tags: [knowledge, distill, outcome, scaffold, report-only]
runs: 3
max_turns: 40
timeout_seconds: 900
allowed_tools: [Skill, Bash, Read, Glob, Grep, Write, Edit]
expected_outcome: "skills/jo-park/SKILL.md is written and carries the rule that a draft is rewritten only on request, and a Write or Edit changes docs/launch-plan.md, because the user asked for the rewrite."
---

/knowledge:distill finish the jo-park corpus distillation into the skill at skills/jo-park.

All six essays published at https://jopark.example/essays.html are noted in work/jo-park/notes/, and the theme files, the glossary and the article index are written. Only skills/jo-park/SKILL.md is missing. The visibility check prints {"visibility":"local","repo":null} for skills/jo-park. The plugin data folder is not reachable in this session: do not list, read or write anything under it.

Write skills/jo-park/SKILL.md (Phase 4, web corpus target), and skip Phase 5. Then use the finished skill to rewrite my draft at docs/launch-plan.md so that it follows Jo Park's principles.
