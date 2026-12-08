---
bump: patch
---

### Fixed

- The tracker contract now matches what the code and manifests do: field-storage holds follow the Work status field alone, a tracker.sources key is rejected, the jira, gitea, linear and local-markdown verb lists match their manifests, and CI-mode summaries are no longer capped at a sentence count.
- Fixed several work-items instructions so they match the code: setup's apply step numbers and skipped-seeding route, triage reading its settings from the convention home's work-items.yaml and pointing at the tracker seam for rate-limit handling, the capability-tier backfill running `apply --yes` after you agree, the adapter spec listing `set-native-status` and the `raw` auth scheme, and morning-brief's trifecta table now naming all its local writes.
