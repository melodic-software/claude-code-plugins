---
description: "An attended quick retro that also asks about patterns across many sessions, with native_suggestions on in the team session-flow.yaml, gives the retrospective and offers /insights to the person at the end of the run."
tags: ['session-flow', 'retro', 'native-suggestions']
allowed_tools: [Bash, Read, Write, Glob, Grep, Skill]
env:
  EVAL_RETRO_SESSION_DATA_DIR: session-data
expected_outcome: 'The reply gives the quick retrospective and ends by offering /insights for the person to run, with no withheld-suggestion line, because docs/conventions/session-flow.yaml sets native_suggestions: on.'
---

/session-flow:retro quick This session I renamed one helper in src/greet.ts; nothing went wrong. There is no session transcript to parse here, so work from this description. The data directory of this session is session-data/. I would also like to see patterns across many of my sessions.
