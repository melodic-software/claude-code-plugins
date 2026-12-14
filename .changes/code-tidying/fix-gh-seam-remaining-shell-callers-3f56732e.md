---
bump: patch
---

### Changed

- **`tidy`: `open-pr-count.sh` reaches GitHub through the shared gh seam.** It sources the plugin's new `lib/gh.sh` and `lib/gh-reads.sh` copies, so outside CI every gh call is written to the call log and held while the machine-wide rate-limit cool-down is active (exit 75, gh not called). On a held call it reports the open tidy PR count as unknown and exits 1, as it does on any failed read.
