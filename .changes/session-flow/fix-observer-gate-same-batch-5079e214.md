---
bump: patch
---

### Fixed

- The live observer's gate check now sees the other tool calls in the message that made the held command. Its fork reads the transcript as the main thread last sent it, which ends before that message, so a Read or a log write made beside a `git push` or `gh pr merge` was invisible and the check refused commands a sibling call had already satisfied. The gate prompt now lists those calls (the step's `toolUses`, or the calls made so far while the step still streams) and tells the check to count each as done.
