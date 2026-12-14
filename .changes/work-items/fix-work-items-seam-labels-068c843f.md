---
bump: patch
---

### Fixed

- A YAML binding reads a plain `null` or `~` after a key or a list dash as JSON `null`, as a JSON binding already did. An option set to it takes its default, and a list entry set to it is rejected. `role_labels.human-gated: null` set the label to the text `null`; it now keeps the default. A quoted `"null"` is still text.
- A role label, `hold_labels` entry or `hold_states` entry that holds only whitespace is a configuration error, as an empty one already was. The merge gate trims such a label and falls back to its default, so the tracker seam and the gate disagreed about which label holds an item.

### Changed

- The hold-states default is read from one helper in `lib/labels.sh` instead of three copies.
