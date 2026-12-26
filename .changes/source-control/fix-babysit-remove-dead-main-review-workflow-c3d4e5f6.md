---
bump: patch
---

### Fixed

- Remove the dead `pr-review-main.yml` artifact/check-run/pending-run reader (`babysit_gh_main_reviews.py` and `babysit_merge_evidence._main_reviews`) while keeping the fail-closed `lane-source-changed` hold and carried `CRITICAL` tracking for lane-source pull requests.
