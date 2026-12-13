---
bump: patch
---

### Fixed

- **The tracker seam rejects an empty or non-string role label.** A `config.role_labels` entry set to `""` (or to a number, boolean, list or map) now fails the binding read with `invalid config.role_labels.<role>`, as an empty `hold_labels` or `hold_states` entry already did, instead of falling back to the default label. An absent or `null` entry still keeps the default. The schema requires a non-empty string too. This matches what `reference/label-taxonomy.md` and `reference/tracker-seam.md` already said: an empty role value is a configuration error.
