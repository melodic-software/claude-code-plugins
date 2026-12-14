---
bump: major
---

### Changed

- **Breaking:** a role label, `hold_labels` entry or `hold_states` entry that holds only whitespace is a configuration error that stops every tracker command, as an empty one already was. So is a plain `null` entry in a YAML `hold_labels` or `hold_states` list. To migrate, remove the entry or give it a label name.
- The hold-states default is read from one helper in `lib/labels.sh` instead of three copies.

### Fixed

- A YAML binding reads a plain `null` or `~` after a key or a list dash as JSON `null`, as a JSON binding already did. A role label, hold list or other optional setting of the seam set to it takes its default. A quoted `"null"` is still text.
