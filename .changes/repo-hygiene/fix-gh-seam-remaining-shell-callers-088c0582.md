---
bump: patch
---

### Changed

- **`clean`: the branch and stash audits reach GitHub through the shared gh seam.** `git-branch-audit.sh` and `lib/clean-common.sh` source the plugin's new `lib/gh.sh` and `lib/gh-reads.sh` copies, so outside CI every gh call is written to the call log and held while the machine-wide rate-limit cool-down is active (exit 75, gh not called). On a held call the pull-request map reads `PRDataUnavailable` and a remote branch reads `UNKNOWN`, as on any failed read. The copies come with `lib/yaml-subset.awk` and `lib/resolve-convention-home.sh`, so the seam follows the repository's `github-access` settings.
