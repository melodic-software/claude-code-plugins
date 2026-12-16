---
bump: patch
---

### Changed

- Replace sealed job-output carriers in `upstream-apply-changelog.yml` with scan-gated short-lived staged artifacts verified by a SHA-256 manifest, and decouple `scripts/lane-transcripts/` into self-contained `envelope.mjs` and `keygen.mjs`.

### Removed

- Retire `.github/lane-keys/scan-carrier.pub`, `.github/actions/seal-lane-output/`, `.github/actions/open-lane-output/`, `.github/actions/setup-maintenance-scan/`, `scripts/check-scan-carrier-secret-shadow.{sh,test.sh}`, and the `pr-pipeline-scan-carrier` environment binding.
