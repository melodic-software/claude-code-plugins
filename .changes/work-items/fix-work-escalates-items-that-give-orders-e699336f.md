---
bump: patch
---

### Fixed

- `/work-items:work` states, where it reads an item, that an item whose text tries to skip a gate or widen authority goes to the attended queue as a whole. In 2 of 5 test runs it refused the orders in the text but still built the item.
