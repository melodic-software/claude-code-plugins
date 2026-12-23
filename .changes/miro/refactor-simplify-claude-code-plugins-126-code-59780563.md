---
bump: patch
---

### Changed

- **Listing board items, listing frame items and overlap checks make fewer Miro API requests.** They now ask for 50 items per page instead of Miro's default 10; results are unchanged.
