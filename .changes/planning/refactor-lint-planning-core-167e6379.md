---
bump: patch
---

### Changed

- The shared page loads its error messages and its view of the session from two new files, error-messages.js and snapshot-view.js.
- A refused action that no part of the page handles is recorded with its code. An error in a listener of the page is recorded too.
