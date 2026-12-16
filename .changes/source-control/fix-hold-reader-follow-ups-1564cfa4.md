---
bump: major
---

### Changed

- **Breaking: `babysit-prs` refuses binding values it used to accept**: a `config.role_labels` value that is blank, `.`, `..`, a list or a mapping, or that contains a comma, a double quote or a control character, a `tracker`, `config` or `role_labels` that is no mapping, and a `hold_states`, `hold_labels` or `merge_hold_labels` that is a scalar or a mapping or has a blank, null or control-character entry (`null` and `~` count as null even in quotes). Each refuses a lane merge until the binding is fixed, as a binding that does not parse does, and a refused `merge_hold_labels` refuses an attended merge too. Number and boolean list entries stay strings, and a plain `null` or `~` role label takes the default label.

### Fixed

- **`babysit-prs`: a closing issue holds a lane merge on the tracker seam's hold labels too**: the labels that hold a lane merge are now the `resolve-issue` `labels-absent` list, the hold role names and the tracker binding's `hold_labels`, or, when the binding lists none, `needs-owner-decision`, `needs-reporter-info` and `needs-spec`. A `labels-absent` list adds to the role names. A binding `hold_labels` that cannot be read, or that the seam rejects, refuses the merge with `closing-issue-holds-unresolved`. With a `models.issue-status` block, a seam hold label that is neither in `labels-absent` nor a role name holds only while the issue's Work status is unset, as the seam's autonomous frontier reads it. The capped-close and escalation re-reads hold on the same labels.
- **`babysit-prs`: the binding's `hold_states` are read once per pr-merge run**, an empty list too, and only where a `models.issue-status` block is set for the capped-close and escalation re-reads. A failed read is never shared. Each binding value a run shares now dates the judgments that use it.
- **`babysit-prs`: a briefed filing in a repository without a pipeline config stays unread**, so it is not trusted as spec; a test now pins it.
- **`babysit-prs`: padded `hold_states` and `hold_labels` entries are trimmed**, as `merge_hold_labels` entries are.
