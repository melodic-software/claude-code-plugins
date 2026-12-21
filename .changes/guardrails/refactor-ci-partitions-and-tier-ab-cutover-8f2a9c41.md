---
bump: patch
---

### Changed

- `guardrails`: compare `CLOUD_SHFMT_PIN` against installed `shfmt --version` in `cloud-shfmt.test.sh` after retiring the local `setup-pinned-shfmt` action in favor of `ci-workflows`.
