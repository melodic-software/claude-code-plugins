---
bump: major
---

### Changed

- **Breaking:** `create-item` on GitHub exits `1` when the hold-state field write fails, after applying the status names and the human-gated role label as labels and printing the created item. To migrate, treat exit `1` with a printed item as a created item: report it, set its Work status by hand, and do not create it again.
- **Breaking:** on Work status field storage, `list-frontier --autonomous` reads an unset Work status as no status, so the item's labels decide its hold. To migrate, set the Work status of an item that should be on the frontier, or remove its hold labels.
