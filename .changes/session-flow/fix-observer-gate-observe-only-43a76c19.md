---
bump: patch
---

### Fixed

- The observer's command gate now waits for the other calls made before the command in the same message to finish before it checks, so a call still running no longer counts against the command. A call still running at `observer_gate_timeout_seconds` ends the check as `timeout`, with a `pending` count on its usage row.
- The default `observer_gate_pattern` now also covers `gh pr ready`, `edit` and `close`, `gh issue edit` and `close`, `gh release create`, `edit`, `delete` and `upload`, and `gh api graphql` mutations.
- At the default `observer_gate_refusals` of `0` the gate is observe-only for every finding: each is recorded as `observed` with the finding, its category and the redacted command, a finding of an `observer_defer_kinds` category included, and no command is refused.
