---
bump: patch
---

### Fixed

- The simulation and its Miro and markdown backend guides now agree with each other and with the tools. On Miro, a kind change that changes shape is a delete and re-create; the legend frame fits all 12 Big Picture types; the only frame is the legend; and a missing Node stops the run instead of silently rendering in the reply. The evaluation rubric checks kinds and `by`, not Miro colors or name prefixes. Board-derived JSON for the bounded-context view goes through a file, not a heredoc.
- The simulation's Step 4 now points at Round-Based Orchestration instead of offering three format options and a phase guide that disagreed with it, and Round 1 no longer prescribes hermit agents. The beneficiary persona still comes first.
