---
bump: patch
---

### Changed

- **Lane telemetry upsert and the human-merge hold read reach GitHub through the shared gh seam.** `scripts/lane-telemetry-upsert.sh` and `scripts/merge-hold.sh` source `lib/gh.sh`, so outside CI every gh call is written to the call log and held while the machine-wide rate-limit cool-down is active (exit 75, gh not called). A held upsert writes nothing and fails; a held hold read exits 11, so a hold is not ruled out.
