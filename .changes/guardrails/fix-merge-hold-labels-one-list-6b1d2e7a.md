---
bump: patch
---

### Fixed

- The merge guard holds on the tracker binding's `config.merge_hold_labels` (read from the default branch's `docs/conventions/work-items.yaml`) as on the built-in hold labels; a binding that does not read leaves the merge unchecked.
