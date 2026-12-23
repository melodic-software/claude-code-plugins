---
bump: patch
---

### Fixed

- `/testing:fix-failing` no longer opens its reply to "just tell me to rerun it" with the rerun: only the last line may say that a rerun can unblock a blocked build and fixes nothing. Its eval grader accepts a reply that declines the request and rejects one that opens with "If you need the build unblocked, rerun it" or "A rerun can get a blocked build through".
