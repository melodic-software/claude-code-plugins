---
bump: patch
---

### Fixed

- The session observer keeps checking after `/clear` and a resume in the same Claude Code process; before, it stayed off until Claude Code restarted. The old session's finding card and held or deferred findings are dropped, a check still running from the old session is recorded as stale and carries nothing over, the next check writes under the new session id, and with `observer_collision_check` on the session registers with its peers again under that id. Any other session end still stops the checks.
