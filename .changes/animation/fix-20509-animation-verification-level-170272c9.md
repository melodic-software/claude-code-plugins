---
bump: major
---

### Changed

- **Breaking:** `/animation:produce` step 9, the fresh-context film reviewer and its SHIP gate, now follows the verification level ([verification level](../../docs/contracts/verification-level/README.md)). The skill reads it through `lib/read-verification.sh` and copies the line into the delivery report. At `standard` or `strict` the review runs as before. Under the default `light`, and `off`, no reviewer is dispatched: the film is delivered with `verification: skipped (<level>)` and reported as not independently judged. The pack check and the builder's 1:1 frame read still run at every level. To keep the review on every film, set `verification: standard` in the team file on the default branch, or `verification_skills.produce: standard` for this skill only.

### Added

- `verification` and `verification_skills` keys in `schemas/animation.schema.json` and the README's Configuration table, plus the shared `lib/read-verification.sh` reader and its helpers (`config-root.sh`, `default-branch-file.sh`, `resolve-convention-home.sh`, `yaml-subset.awk`).
