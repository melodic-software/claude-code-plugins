---
bump: minor
---

### Changed

- `create-item` on GitHub exits `1` when the hold-state field write fails, after applying the status names as labels and printing the created item.
- On Work status field storage, `list-frontier --autonomous` reads an unset Work status as no status, so the item's labels decide its hold.
