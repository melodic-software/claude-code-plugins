---
bump: patch
---

### Fixed

- The live observer's gate check now sees the other tool calls in the message that made the held command. Its fork reads the transcript as the main thread last sent it, which ends before that message, so a Read or a log write made beside a `git push` or `gh pr merge` was invisible and the check refused commands a sibling call had already satisfied. The gate prompt now lists the calls that message made before the held command, each marked `ok`, `pending` or `failed` (refused or errored), and tells the check to count only an `ok` one as a step the command needs.
