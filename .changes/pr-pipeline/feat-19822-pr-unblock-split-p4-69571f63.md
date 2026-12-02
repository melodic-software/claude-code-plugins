---
bump: minor
---

### Changed

- The `pr-unblock` lane runs each activity in its own workflow, `pr-unblock-<activity>.yml` (lanes `pr-unblock-resolve-conflicts`, `pr-unblock-address-feedback`, `pr-unblock-review-dependency`, `pr-unblock-fix-ci`, `pr-unblock-sync-shared-copies`, `pr-unblock-fix-test-scope`), and the dispatchers send each activity there with no `activity` input. Check runs are named `pr-unblock-<activity> / <leaf>`; every reader also accepts `pr-unblock / <leaf>` until `pr-unblock.yml`, now retiring, is removed. A manual address-feedback round is `gh workflow run pr-unblock-address-feedback.yml -f pr-number=<n>`. `lanes.pr-unblock.enabled: false` stops the four model lanes and `pr-unblock.yml`; the two no-model lanes stop only on the kill switches.
