---
bump: patch
---

### Fixed

- A number setting in `docs/conventions/pr-pipeline.yaml` that the merge gate cannot read now leaves a note that names the file, the setting, the allowed range, the fix, and what is not a fix. Before, the note said only that the value "is not a count".
- The babysit guard contract now says that `babysit_merge.py --unattended --merge` can convert a held pull request to a draft and mark it ready again. Before, it said that `toggle` ran only by hand.
