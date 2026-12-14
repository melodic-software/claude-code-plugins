---
bump: none
---

Makes three eval checks of the `teach` skill stricter about asking where files go: `te-root-ask-once` fails a second question about another place, and `te-root-headless-skip` and `te-root-adopt-existing` catch a request to confirm the location. The `te-root-adopt-existing` prompt no longer asks what Claude needs before creating the workspace. No skill behavior changes.
