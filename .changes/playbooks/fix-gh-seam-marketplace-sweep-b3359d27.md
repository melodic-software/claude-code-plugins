---
bump: patch
---

### Changed

- **`repo-sweep`: the sweep scripts reach GitHub through the shared gh seam.** `guard.sh`, `history.sh`, `state.sh` and `tick.sh` source the plugin's new `lib/gh.sh` and `lib/gh-reads.sh` copies, so outside CI every gh call is written to the call log and held while the machine-wide rate-limit cool-down is active (exit 75, gh not called). `history.sh` falls back to commit trailers on a held read, as it does when gh is unavailable; the other three exit 75.
