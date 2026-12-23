---
bump: minor
---

### Added

- The commit-convention guard and the `commit-msg` hook read the convention from the repository that `standards_repository` in `docs/conventions/source-control.yaml` names, when the repository sets no pattern of its own. A repository that names one and enforced nothing before is now checked, pull request titles in the guard included. They read a local checkout: `STANDARDS_DIR`, or the one lefthook keeps in the clone. With no checkout they say so and let the commit through.
