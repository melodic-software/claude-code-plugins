---
bump: patch
---

### Fixed

- `/work-items:morning-brief` names its one outbound exception in the lethal-trifecta table: it publishes a page through the Artifact tool only after confirming in the upstream docs that the page is seen by the operator's account alone, and never shares it, so the outbound leg stays cut. Each run publishes a new artifact and never updates an earlier one the operator may have shared.
