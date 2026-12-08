---
bump: patch
---

### Fixed

- The babysit safety reference now says when `/source-control:pull-request` arms auto-merge (pinned to the head, after the user approves the merge or its merge-after-AI-review rules pass), as its merge phase already does, and names the merge pipeline that arms lane pull requests natively in place of merge scripts and branch writers that no longer exist. Babysit itself still never arms auto-merge.
