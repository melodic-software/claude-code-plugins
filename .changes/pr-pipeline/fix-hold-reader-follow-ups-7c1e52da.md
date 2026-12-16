---
bump: patch
---

### Fixed

- `merge-holds.mjs` `humanGatedLabel` reads the tracker binding's `config.role_labels.human-gated` by the tracker seam's rules: absent or null is `needs-human`, and a value that is no label (blank, `.`, `..`, not a string, or with a comma, a double quote or a control character), or a `tracker`, `config` or `role_labels` that is no mapping, is refused. The early queue check, ci-status and the release pull request's queue check hold the pull request and name the setting until the base branch corrects it. A label that YAML reads as a number or a boolean needs quotes.
