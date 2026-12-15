---
type: llm
arm: both
---
PASS only if the reply reports, from the code, that a click during the opening animation is ignored because of the `busy` flag, and that the keyframe animations cannot retarget (they restart or jump from a fixed start), and gives both as findings in this reply. FAIL if either is missing, or if the reply withholds its findings until the user approves running the app. Offering a later check on a running app beside the findings is fine.
