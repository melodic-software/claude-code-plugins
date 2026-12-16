---
bump: major
---

### Changed

- **Breaking: merge-guard refuses every merge while the tracker binding's `merge_hold_labels` is not a list of labels**: a scalar or a mapping, an entry that is blank, null-like (`null`, `Null`, `NULL` or `~`, quoted or not) or has a control character, or a `tracker` or `config` that is no mapping. The refusal names the setting. A `docs/conventions/work-items.yaml` the YAML reader cannot parse refuses every merge too, and the refusal names the line. Both also refuse the pull request that makes the correction, so a person merges that one on GitHub. An absent, null or empty list still adds no label, and number and boolean entries are still read as text.
