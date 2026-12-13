---
bump: patch
---

### Fixed

- The observer's command gate now waits for the other calls made before the command in the same message to finish before it checks, so a call still running no longer counts against the command. The wait goes on the usage row as `waitMs`, kept out of the check's `latencyMs`. In the background (the default) it waits however long they run, up to the end of the message's step, and tells the check the command already ran; a pause during the wait skips the check, and the findings already reported or disputed are read once the wait ends. A call still running when that step ends, or when the hold on a command ends (`observer_gate_refusals` 1 or more), ends the check as `timeout`, with a `pending` count on its usage row.
- The default `observer_gate_pattern` now also covers `gh pr ready`, `edit` and `close`, `gh issue edit` and `close`, `gh release create`, `edit`, `delete` and `upload`, and `gh api graphql` mutations, flags before `graphql` included.
- At the default `observer_gate_refusals` of `0` the gate is observe-only for every finding: each is recorded as `observed` with the finding, its category and the redacted command, a finding of an `observer_defer_kinds` category included, and no command is refused.
