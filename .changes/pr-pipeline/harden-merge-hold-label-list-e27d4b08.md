---
bump: patch
---

### Fixed

- `merge-holds.mjs` `mergeHoldLabels` refuses a tracker binding `merge_hold_labels` that is not a list of labels: a scalar or a mapping, an entry that is not a string or is blank, null-like or has a control character, or a `tracker` or `config` that is no mapping. The early queue check, ci-status and the release pull request's queue check hold the pull request and name the setting until the base branch corrects it. An entry that YAML reads as a number or a boolean needs quotes.
- The release pull request's rebuild check reports `held=true` beside `rebuild=false` whenever a hold label stops a rebuild.
