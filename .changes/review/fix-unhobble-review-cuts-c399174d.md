---
bump: minor
---

### Added

- `scripts/review-settings.mjs` resolves `fanout_diversity`, `fanout_act_on_cap`, `reproduce_findings` and `reproduce_findings_floor`, and prints each value with the layer that set it. `/review:fanout` runs it instead of resolving the layers by hand. It finds `review.yaml` in the convention home the repository binds, and skips it when the reviewed change edits that file, changes how git checks it out, or moves the home.

### Changed

- `/review:fanout fix` uses the output of `fix-pass-merge-set.mjs` as printed; the hand-applied rules moved to a file read only when the script cannot run or its output looks wrong.
- `/review:fanout` keeps the official `code-review` plugin's comment path in its own file, read only when you ask to post the comment.
