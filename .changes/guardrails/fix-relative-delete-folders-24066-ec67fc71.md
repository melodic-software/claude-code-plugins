---
bump: patch
---

### Fixed

- `block-root-delete-target` judges a relative delete only from the folders it can run in. A `cd` in a subshell that has ended, or one that a later `cd FOLDER &&` replaced, no longer causes a refusal.
