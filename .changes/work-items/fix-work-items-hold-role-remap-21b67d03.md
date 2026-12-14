---
bump: minor
---

### Changed

- The `human-gated` and `owner-decision` hold labels resolve through `config.role_labels` in the default `hold_labels` and `hold_states` lists, on label and field storage. The role's default name stays in those lists, so an item that carries either name is off the autonomous frontier. Set `hold_labels` or `hold_states` to use a different list. `needs-human` as a label always holds on label storage.
- `create-item` on GitHub writes a `human-gated` or `owner-decision` role label to the `Work status` option that names the role.

### Fixed

- The binding schema accepts `null` for a role label and for `hold_labels` and `hold_states`, which the seam already reads as the default.
