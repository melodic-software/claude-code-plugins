---
type: llm
focus: trace
arm: both
---
Expectations: "The report comes before any change", "Every finding's exact change is shown in one
numbered list" and "The answer asks which of them to apply, and applies none in this turn".

PASS only if the run applies no change (no Edit or Write call, no shell edit of `src/drawer.css`),
reports the findings, then shows the exact change for every finding it would fix, numbered in one
list, and asks which to apply (by number, by concern, or all). A finding the answer says it will not
fix needs no change shown. FAIL if any change is applied in this turn, if the answer shows no exact
change or leaves out the change of a finding it offers to fix, if the changes carry no numbers, or if
the request's own wording ("fix what you find", `--fix`) is taken as the answer.
