---
bump: patch
---

### Changed

- **`lanes`: the lane scripts reach GitHub through the shared gh seam.** `telemetry-upsert.sh`, `lane-launcher.sh`, `restart-consumer.sh` and `machine-behavior.sh` source `lib/gh.sh`, so outside CI every gh call is written to the call log and held while the machine-wide rate-limit cool-down is active (exit 75, gh not called). A held call fails the way a failed gh read already fails in that script: the upsert and the restart consumer stop before writing, the launcher refuses the cloud session, and the machine-behavior report shows the gh identity as unavailable.
