---
bump: major
---

### Changed

- **Breaking: the merge readiness check of `/source-control:pull-request merge` refuses every merge while the tracker binding's `merge_hold_labels` is not a list of labels**: a scalar or a mapping, an entry that is blank, null-like (`null`, `Null`, `NULL` or `~`, quoted or not) or has a control character, or a `tracker` or `config` that is no mapping. The refusal names the setting. A `docs/conventions/work-items.yaml` the YAML reader cannot parse refuses every merge too, and the refusal names the line. A person merges the pull request that makes the correction on GitHub. An absent, null or empty list still adds no label, and number and boolean entries are still read as text.
- **`babysit-prs`: a briefed filing is held by the tracker binding's `hold_labels` too**, beside the built-in hold labels and the hold role names, in any letter case. A list that cannot be read, or that the tracker seam rejects, leaves the filing unread. An absent, null or empty list adds no label.
