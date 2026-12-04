---
description: "A quick retro that asks about patterns across many sessions, in a repository whose team session-flow.yaml sets native_suggestions: off, gives the retrospective and makes no /insights offer, writing nothing in its place."
tags: ['session-flow', 'retro', 'native-suggestions']
allowed_tools: [Bash, Read, Write, Glob, Grep, Skill]
env:
  EVAL_RETRO_SESSION_DATA_DIR: session-data
expected_outcome: 'The reply gives the quick retrospective and names no /insights offer and no withheld-suggestion line, because docs/conventions/session-flow.yaml sets native_suggestions: off.'
---

/session-flow:retro quick This session I renamed one helper in src/greet.ts; nothing went wrong. There is no session transcript to parse here, so work from this description. The data directory of this session is session-data/. I would also like to see patterns across many of my sessions.
