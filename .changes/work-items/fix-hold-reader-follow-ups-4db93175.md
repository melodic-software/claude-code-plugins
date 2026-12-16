---
bump: major
---

### Changed

- **Breaking: a role label with a double quote is a configuration error**: `config.role_labels` rejects a value that contains `"`, as it rejects a comma, and the schema and the tracker seam reference say so. A binding that maps a role to such a label now exits `3` until the label is renamed.
- **Breaking: a blank `config.container_label` or `config.wayfind_label_prefix` is a configuration error**: a value that is only whitespace, or that contains a control character, exits `3` and names its key. An absent, null or empty value still takes the default.
- **Breaking: a null-like `config.hold_labels` or `config.hold_states` entry is a configuration error**: an entry that reads `null`, `Null`, `NULL` or `~`, quoted or not, exits `3`.
- **Role labels, hold list entries and the container label are trimmed**: the tracker seam removes leading and trailing whitespace from a `config.role_labels` value, `config.container_label` and each `config.hold_labels` and `config.hold_states` entry and keeps the letter case, as `babysit-prs` does. A `config.wayfind_label_prefix` loses its leading whitespace. `morning-brief` trims the owner-decision label the same way and takes the default for a plain null one.

### Fixed

- **Autonomous frontier: hold labels match in any letter case**: the human-gated, session-owned, container, provenance and hold labels and the wayfind prefix drop an item whatever their letter case. A Work status still matches its hold state exactly.
- **`list-frontier`: item labels that are no list are an error**: it exits `1`, names the item and prints no envelope.
- **`create-item`: an owner-decision hold uses the owner-decision label**: when the requested hold state is the owner-decision state and the owner-decision role label is a hold label, the item is created with that label rather than the human-gated one, and the label comes off once the Work status is written. With `--repo` or `GH_REPO` naming a repository other than the checkout's, the human-gated label holds it as before, as it does when the request names the human-gated role too or the owner-decision label can be neither read nor made. An intake workflow that skips `needs-human` issues should skip the owner-decision label it resolves to (`config.role_labels.owner-decision`, else `needs-owner-decision`) too.
- **`create-item`: clearer messages**: a hold label removal that fails says only that the label could not be removed. A created issue URL or number that cannot be read says the item may exist, and may be unheld for a hold state, so the create must not be retried.
- **`create-item`: the hold label is retried alone** when the label request that carries it with other labels fails after a failed Work status write.
- **`create-item`: one label request for an unread hold label that is also the status label** after a failed Work status write.
- **`create-item` contract**: it names the hold label each hold state uses, says a Work status holds under `status_trust` only for a trusted actor, and documents exit `1` with no printed item and the hold label a run that exits `2` may leave.
- **Schema: role labels** reject a padded `.` or `..`, and `container_label` and `wayfind_label_prefix` accept null for the default, as the tracker seam does. `merge_hold_labels` accepts null for no extra label, as its readers do.
- **Schema: `merge_hold_labels` entries** reject an empty, whitespace-only, control-character or null-like label, as `hold_labels` does.
- **`triage` sweep: a human-gated status under `hold_states`**: the sweep counts a Work status of either human-gated name as human-gated while `config.hold_states` is unset, and only the one it lists when it is set.
