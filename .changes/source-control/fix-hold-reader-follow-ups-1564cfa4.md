---
bump: patch
---

### Fixed

- **`babysit-prs`: a closing issue holds a lane merge on the tracker seam's hold labels too**: the labels that hold a lane merge are now the `resolve-issue` `labels-absent` list, the hold role names and the tracker binding's `hold_labels`, or, when the binding lists none, `needs-owner-decision`, `needs-reporter-info` and `needs-spec`. A `labels-absent` list no longer replaces the role names. A binding `hold_labels` that cannot be read, or that the seam rejects, refuses the merge with `closing-issue-holds-unresolved`. With a `models.issue-status` block, a seam hold label that is neither in `labels-absent` nor a role name holds only while the issue's Work status is unset, as the seam's autonomous frontier reads it. The capped-close and escalation re-reads hold on the same labels.
- **`babysit-prs`: binding lists are read as the seam reads them**: `hold_states`, `hold_labels` and `merge_hold_labels` raise on a quoted `null` or `~`, on a null entry, and on a scalar, mapping or blank entry. Number and boolean entries stay strings.
- **`babysit-prs`: hold labels match in any ASCII letter case on a briefed filing**, as the tracker seam matches them.
- **`babysit-prs`: the binding's `hold_states` are read once per pr-merge run**, an empty list too, and only where a `models.issue-status` block is set for the capped-close and escalation re-reads. A failed read is never shared.
- **`babysit-prs`: a role label the tracker seam refuses is a binding that cannot be read**: a `config.role_labels` value that is blank, `.`, `..`, a list or a mapping, or that contains a comma, a double quote or a control character, and a `role_labels` that is no mapping, now refuse a merge as a binding that does not parse does. A plain `null` or `~` takes the default label; before, it was read as a label of that name. Tightened check: the test that expected the default label for a blank value now expects the refusal.
- **`babysit-prs`: a briefed filing in a repository without a pipeline config is left unread**, so it is not trusted as spec.
