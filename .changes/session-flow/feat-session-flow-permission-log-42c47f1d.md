---
bump: minor
---

### Added

- `/session-flow:audit-sessions` collect now keeps a permission log per session, `store/v2/<source>/permissions/<session-id>.json` (`permission-log/v1`), so friction stays countable after Claude Code deletes the transcript and the store prunes the record. It holds one compact row per denied call or answered permission prompt, with no per-session cap: time, side (`main`, `subagent` or `workflow`), tool, the call's command line or path redacted and cut to 80 characters, the decision's `source`, `reasonType` and `reasonCode`, the denial kind and the classifier's bracketed category. It stores no typed text. The log is kept 365 days, or the record retention when that is longer. The collector digest changes, so the next collect re-reads every session once and writes the log for each one still in the window.
