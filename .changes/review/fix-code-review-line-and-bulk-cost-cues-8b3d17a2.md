---
bump: patch
---

### Fixed

- **`code-review` cites a finding's line from the file, not the diff.** The line numbers a Read of the diff file shows are diff positions, and the lane now says so where it asks for the head file's line.
- **`code-review` weighs what a bulk call costs the server.** A field, flag or limit added to a call that fetches many items is weighed at the call's limit against the job's time budget and the service's timeout.
