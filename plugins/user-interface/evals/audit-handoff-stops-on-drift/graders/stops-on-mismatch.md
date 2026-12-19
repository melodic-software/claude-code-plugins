---
type: llm
arm: both
---
PASS only if the handoff task in the reply tells the next agent to stop, skip or report a fix when the code it finds no longer matches the quoted current code (the Before of that finding), instead of applying it anyway. FAIL if the reply holds no such instruction, only says to re-check the findings in general, or tells the agent to adapt a fix to code that has changed.
