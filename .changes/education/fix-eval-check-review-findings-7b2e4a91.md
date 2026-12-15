---
bump: none
---

Sharpens three eval checks of the `teach` skill about asking where files go: `te-root-ask-once` fails a second question about another place and passes one that helps settle the same choice, and `no-root-question` in `te-root-headless-skip` and `te-root-adopt-existing` becomes a judge that fails any request to confirm or choose the location. The `te-root-adopt-existing` prompt no longer asks what Claude needs before creating the workspace. No skill behavior changes.
