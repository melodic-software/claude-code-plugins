---
bump: patch
---

### Fixed

- The tracker contract now matches what the code and manifests do: field-storage holds follow the Work status field alone (session-owned and provenance labels still exclude the item), a tracker.sources key is rejected, and the jira, gitea, linear and local-markdown verb lists match their manifests.
- Fixed several work-items instructions so they match the code: setup's apply step numbers and skipped-seeding route, triage reading its settings from the convention home's work-items.yaml and pointing at the tracker seam for rate-limit handling, the capability-tier backfill running `apply --yes` after you agree, the adapter spec listing `set-native-status` and the `raw` auth scheme, morning-brief's trifecta table now naming all its local writes, and the CI-mode `summary` example no longer capping it at two or three sentences, since a verify-close run writes one line per checked item.
- The `triage_repro_count` and `triage_objection_window_hours` option descriptions now name the convention home's work-items.yaml as the repository layer.
