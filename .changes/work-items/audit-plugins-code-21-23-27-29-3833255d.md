---
bump: major
---

### Changed

- **Breaking:** the tracker seam rejects an empty or non-string role label. A `config.role_labels` entry set to `""` (or, in a JSON binding, to a number, boolean, list or map) now fails the binding read with `invalid config.role_labels.<role>`, and every seam verb exits 3, as an empty `hold_labels` or `hold_states` entry already did; before, it fell back to the default label. A `config.role_labels` that is not a map fails the same way, naming `config.role_labels`. An absent entry still keeps the default. The schema requires a non-empty string too. This matches what `reference/label-taxonomy.md` and `reference/tracker-seam.md` already said: an empty role value is a configuration error. Migrate by removing the empty entry or setting it to a label.
