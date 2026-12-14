---
bump: major
---

### Changed

- **Breaking:** a `config.hold_labels` or `config.hold_states` entry that contains a control character is a configuration error that stops every tracker command. To migrate, remove the control character from the entry.

### Fixed

- On GitHub, `create-item` creates an item whose requested status is a hold state with the human-gated role label too, so the item is held from creation even when the later Work status and label writes fail, and removes that label once the Work status is written. On the `gh issue create` path it first makes the label when the repository lacks it, since that command refuses a missing label.
- When both hold roles are remapped to one label, the default `hold_states` lists it once.
- When the default hold lists cannot be built, the tracker names that, not `config.hold_labels` or `config.hold_states`.
