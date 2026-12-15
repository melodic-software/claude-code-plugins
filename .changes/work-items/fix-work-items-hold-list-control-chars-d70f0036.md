---
bump: major
---

### Changed

- **Breaking:** a `config.hold_labels` or `config.hold_states` entry that contains a control character is a configuration error that stops every tracker command. To migrate, remove the control character from the entry.
- **Breaking:** a `config.role_labels` value of `.`, `..` or one that contains a comma is a configuration error that stops every tracker command. To migrate, rename the label.

### Fixed

- On GitHub, `create-item` creates an item whose requested status is a hold state with the human-gated role label too, so the item is held from creation even when the later Work status and label writes fail, for a token with push access. It removes that label once the Work status is written, unless the binding sets `config.github.status_trust`, where the label stays as the hold until the person who resolves it removes it. On the `gh issue create` path it first makes the label when the repository lacks it, since that command refuses a missing label; when it can neither read nor make it, it warns and creates the item held by its Work status alone (under `status_trust`, it applies the label after the create and exits `1` with the item printed when it cannot; a fallback to the REST create carries the label), and applies the label after the create, in a request of its own, if that Work status write fails. A held item now opens with the human-gated label, so workflows that skip items opened with it skip these too.
- When both hold roles are remapped to one label, the default `hold_states` lists it once.
- When the default hold lists cannot be built, the tracker names that, not `config.hold_labels` or `config.hold_states`.
