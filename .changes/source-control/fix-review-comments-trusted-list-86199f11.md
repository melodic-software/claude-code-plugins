---
bump: patch
---

### Fixed

- `/source-control:pull-request review-comments` no longer returns the words of a collaborator whom the repository's trusted-actor list does not name. A repository without that list keeps every collaborator.
