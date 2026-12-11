---
bump: patch
---

### Fixed

- The friction collector now keys a tool call the person cancelled while it was in flight (`toolDenialKind: cancelled`) as `denied/cancelled` instead of `denied/rule` or `denied/user-rejected`, and `friction.py cause` hints it `person-interrupted`. The event stays counted.
