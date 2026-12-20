---
bump: patch
---

### Changed

- `hooks`: run the `SessionStart` `prerequisites-fleet.mjs` hook in the background (`"async": true`) while keeping `node-notice` synchronous, record both modes in `README.md`, and verify both in `prerequisites-fleet.test.mjs` (#20552, #20649).
