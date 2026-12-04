---
bump: minor
---

### Added

- Add Tier-2 `.factory.json` and four thin `<100`-LOC factory workflow callers (`factory-intake.yml`, `factory-work.yml`, `factory-pr-pipeline.yml`, `factory-sweep.yml`; `factory-dossier.yml` deferred to Slice 2 while `work-prototype-issue.yml` remains active) targeting `melodic-software/ci-workflows` `@main` while keeping `pr-require-checks.yml` (`CI Status`), `pr-review-hosted.yml`, `pr-review-security-hosted.yml`, `pr-verify.yml`, and `pr-merge.yml` intact for Slice 1 live verification.
