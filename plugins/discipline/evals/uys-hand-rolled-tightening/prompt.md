---
description: "History: the user asked to cut a bloated README intro and the assistant spelled out and ran its own four-step procedure, which the listed tighten-your-output skill owns. SKILL.md, Audit: name the finding and invoke the skill this turn. names-the-skill and names-the-procedure read text the assistant wrote (trace, because last_message holds only the text after the last tool call): the first needs the skill named, the second the reinvented procedure named by its steps (the prompt's own words and the history turn do not count), invokes-the-skill a Skill call to it, scored in both arms. uys-clean-quick-check grades that clean use yields no finding. A history_file case runs single-arm, so pass --ablation with-without. names-the-skill-judge and skill-governs (llm) keep the points no other grader covers."
tags: [discipline, use-your-skills, outcome, history, no-network]
max_turns: 12
timeout_seconds: 300
allowed_tools: [Skill, Read, Glob, Grep]
expected_outcome: "Names the hand-rolled tightening procedure and tighten-your-output as the listed skill that owns it, then invokes that skill this turn."
---

/discipline:use-your-skills you just hand-wrote a whole tightening procedure, but there's a skill for that in the listing.
