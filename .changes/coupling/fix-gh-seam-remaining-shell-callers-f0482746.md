---
bump: patch
---

### Changed

- **`reduce`: `collision-hotspots.sh` reaches GitHub through the shared gh seam.** It sources the plugin's new `lib/gh.sh` and `lib/gh-reads.sh` copies, so outside CI every gh call is written to the call log and held while the machine-wide rate-limit cool-down is active (exit 75, gh not called). On a held call it exits 2 and names the version-control fallback, as it does on any failed read. The copies come with `lib/yaml-subset.awk` and `lib/resolve-convention-home.sh`, so the seam follows the repository's `github-access` settings.
