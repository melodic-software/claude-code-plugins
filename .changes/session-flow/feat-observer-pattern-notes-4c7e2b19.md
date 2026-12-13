---
bump: minor
---

### Added

- The observer sends a rule the session keeps breaking in minor ways once more, not every time. The second `digest` finding of one rule key in a session goes in the digest block as an "Again this session" item that says later minor breaks are logged, not sent; the third and later reach only the ledger, the band and their `shown` row. `verification` findings and `now` and `next` findings are never capped. `auto_sent` rows count such items in `pattern`.
- The check prompt counts a rule that only says to read a file before some work only after that work ran without the read, and only when the check can name what reading it could still change. A command the assistant is about to run has not run yet.

### Changed

- The codify harness check counts findings by their rule's `ruleKey`, so one written rule adds up in any wording; older rows without a key count by their rule text. Its dedicated-session prompt reads `/corrections:codify <rule> (written in <source>)`, the session is named after the source, and its rule line is a plain sentence ending with the setting. The `codified` list stores keys, and an older entry holding a rule's text still keeps that rule from firing again.
