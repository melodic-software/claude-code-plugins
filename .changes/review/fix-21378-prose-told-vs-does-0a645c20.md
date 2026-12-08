---
bump: patch
---

### Fixed

- `/review:council` gives the status a timed-out script member actually returns, `failed (timed-out; no result after <n> s)`, and records it as printed.
- `/review:fanout` starts each Codex review in the background and parses its output file after both runs end, since a review can outlast a foreground Bash call.
- `/review:merge-risk` marks rows `unchecked`, not `disputed`, when the checker stops or fails without returning its JSON array.
