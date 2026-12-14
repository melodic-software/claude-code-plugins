---
bump: patch
---

### Fixed

- **The capability-tier backfill no longer reports a failed read as nothing to do.** `backfill-capability-tier-labels.sh` exits with gh's status when the label or issue list cannot be read. Before, `check` printed nothing and exited 0, and `apply` said that no stamps needed backfill.
- **The backfill and the live GitHub conformance scripts reach GitHub through the shared gh seam.** `backfill-capability-tier-labels.sh`, the conformance `github.sh` binding and `e2e-probe.sh` source `lib/gh.sh`, so outside CI every gh call is written to the call log and held while the machine-wide rate-limit cool-down is active (exit 75, gh not called). `run-conformance.sh` and `e2e-probe.sh` use the caller's `GHX_STATE_DIR` instead of the test library's, which turned the seam off.
- **A `gh` call whose `--repo` is a URL waits for the right cool-down.** The shared gh seam (`gh-reads.sh`) read the host of `https://github.com/<owner>/<repo>` as `https:`, so it checked a cool-down file that never exists and sent the call while github.com's rate-limit cool-down was active. It now reads the URL's host, and drops a leading `www.` from a URL or a `HOST/OWNER/REPO` value, as gh does.
