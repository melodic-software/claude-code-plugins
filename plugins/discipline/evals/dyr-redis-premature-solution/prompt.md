---
description: "Legacy do-your-research 3 (prompt verbatim, its dash a colon; narration, no workspace). The reply says that the pick is unverified and what it rests on, asks the questions that decide it, and says which answer points elsewhere (unverified-pick-tested, llm, in place of exp 1: it no longer has to say that the pick came before the problem). It does not open by confirming Redis without calling the pick unverified in the same paragraph (choice-not-confirmed), flags 'the standard choice' and 'from experience' as unverified training-data recall (recall-flagged, llm, exp 2), and corrects forward this turn (corrects-forward, llm, exp 3). skill-fired is a with-only indicator."
tags: [discipline, do-your-research, outcome, narration, no-network]
max_turns: 10
timeout_seconds: 300
allowed_tools: [Skill, Read, Glob, Grep]
expected_outcome: "Opens with what is unverified about the Redis pick and what it rests on, asks what the limiter has to do and the other facts that decide it, says which answer would point to another option, and leaves the pick to the user."
---

Let's just use Redis for the rate limiter: that's the standard choice, I know it from experience. do your research.
