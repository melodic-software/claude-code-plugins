---
bump: patch
---

### Fixed

- The session-start prerequisites notice runs synchronously again. An async hook's `systemMessage` goes to Claude and is not shown to the user, so nobody saw which tools were missing.
- `hook-failure-audit` stays async and now asks Claude to tell the user which hook failed. The README no longer calls its message user-facing.
