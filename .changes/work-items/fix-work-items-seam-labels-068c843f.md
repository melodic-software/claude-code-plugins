---
bump: patch
---

### Fixed

- A YAML binding reads a plain `null` or `~` after a key or a list dash as JSON `null`, as a JSON binding already did. A role label, hold list or other optional setting of the seam set to it takes its default, and a hold-list entry set to it is rejected. A quoted `"null"` is still text.
- A role label, `hold_labels` entry or `hold_states` entry that holds only whitespace is a configuration error that stops every tracker command, as an empty one already was.

### Changed

- The hold-states default is read from one helper in `lib/labels.sh` instead of three copies.
