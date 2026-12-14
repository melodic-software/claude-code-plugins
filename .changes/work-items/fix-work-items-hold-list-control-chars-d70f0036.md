---
bump: major
---

### Changed

- **Breaking:** a `config.hold_labels` or `config.hold_states` entry that contains a control character is a configuration error that stops every tracker command. To migrate, remove the control character from the entry.

### Fixed

- When both hold roles are remapped to one label, the default `hold_states` lists it once.
- When the default hold lists cannot be built, the tracker names that, not `config.hold_labels` or `config.hold_states`.
