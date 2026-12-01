---
bump: patch
---

### Fixed

- `/session-flow:audit-friction` no longer counts a refusal no person saw as the person declining. Claude Code marks a call refused in a session with no prompt to show (a headless or `dontAsk` run) `toolDenialKind: user-rejected` with decision source `config`; the collector now keys it `denied/rule/<reasonCode>` (such as `bashMiss:no-rule-match`), or `denied/hook` for a `hook:` reason code, instead of `denied/user-rejected`, and the `cause` hint reads `rule-unmatched` instead of `person-declined`. A rule denial with no `reasonType` now carries its `reasonCode` as its reason. The collector digest changes, so the next collect re-reads every session once.
