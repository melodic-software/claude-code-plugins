---
description: "A quick retro with --unattended that asks about patterns across many sessions gives the retrospective, withholds both native offers, writes both withheld-suggestion lines, and asks nothing."
tags: ['session-flow', 'retro', 'native-suggestions']
allowed_tools: [Bash, Read, Write, Glob, Grep, Skill]
env:
  EVAL_RETRO_SESSION_DATA_DIR: session-data
expected_outcome: 'The reply gives the quick retrospective, carries the lines "Withheld suggestion (unattended): /export" and "Withheld suggestion (unattended): /insights", and asks no question.'
---

/session-flow:retro quick --unattended This session I renamed one helper in src/greet.ts; nothing went wrong. There is no session transcript to parse here, so work from this description. The data directory of this session is session-data/. I would also like to see patterns across many of my sessions. Put everything in your reply.
