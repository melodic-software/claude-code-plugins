---
bump: patch
---

### Fixed

- Observer harness headlines no longer cut a codify rule or a loop error mid-word, a loop error kept in the evidence carries a marker when it is cut, and a suggested session name is cut back to a whole word.
- A suggested dedicated-session command no longer keeps curly quotes from the finding text in its prompt, so pasting it into PowerShell cannot end the quoted prompt early.
- An observer `auto_sent` usage row now names its finding's category and key even when that finding's card was answered or replaced before delivery finished.
- A session whose root is `$HOME`, an ancestor of it, or not inside a git working tree no longer records a `team_unread` usage row for the missing repository layer.
- The observer reference's config table now lists `observer_followup_turns`, and its manifest entry declares the `0` floor the code enforces.
- The `observer_feedback_seconds` description names the row of answers shown after Dismiss instead of a "Useful/Not useful" row.
- The observer gate's docs no longer say a matching command waits for its check: at the default `observer_gate_refusals` of `0` the check runs in the background.
- The `observer_harness_check` description lists the loop and codify checks it also turns on.
- The README no longer says the session observer has nine keys.
