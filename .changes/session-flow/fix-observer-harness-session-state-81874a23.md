---
bump: minor
---

### Added

- Observer auto-send: findings that arrive right after an observer turn are held until no check is in flight, then sent together, with any deferred findings, in one follow-up observer turn; `observer_followup_turns` (default 1, 0 keeps the old rule) caps those turns until the person writes again, after which a finding waits for the person's next message as before.

### Fixed

- Observer harness checks: after `/clear` the first turn of the new session is no longer scored as a cache miss against the previous session, and harness rows go to the new session's usage file.
- Observer harness checks: a gap between two steps of one turn past the cache lifetime counts as idle, so a long tool run no longer reports a prefix-change cache miss.
- Observer harness checks: a resumed session reads its context zone, rate-limit resets and shown cache-miss causes back from its usage rows, and rate-limit resets carry across `/clear`, so the same window or crossing is not shown again.
- Observer: every answer row (`sent`, `noted`, `disputed`, `dismissed`, `ignored`, `resolved`, `auto_sent` and the answers after Dismiss) and each `shown` check row carry the finding's `category` and an 8-hex `key`, so answers can be counted per kind.
- Observer: dedicated-session commands (codify, hook latency, cache miss, `fix: session`) start in the git top level of the project directory instead of the session's working directory.
