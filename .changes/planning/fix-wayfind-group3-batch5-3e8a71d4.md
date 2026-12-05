---
bump: patch
---

### Fixed

- close four wayfind misses the #21037 suite left

  - While a bullet waits on the user's choice, the reply ends at that
    question and neither writes out nor describes the closing comment, its
    `Handoff: pending` line, the hand-off or the close.
  - A research item's resolution links the findings file itself,
    `[<file>](<branch URL>/<item key>-<item slug>/<file>)`, never the branch
    or the folder alone.
  - The report after a data-sharing item says its resolution feeds the PRD
    through the closing comment.
