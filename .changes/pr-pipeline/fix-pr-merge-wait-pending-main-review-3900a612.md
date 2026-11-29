---
bump: patch
---

### Fixed

- pr-review-main runs are titled `PR Review Main #<pr> <head>`, and pr-merge waits for a pending main-run review of the head (`main-review-pending`) instead of escalating its earlier-head CRITICAL count to a person.
