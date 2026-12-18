---
bump: patch
---

### Fixed

- `revert-cases.sh materialize` now fetches every case's blobs in one batch in a blobless checkout made by `git init` and a filtered fetch, as actions/checkout makes it, and retries that fetch up to 3 times. Before, it fetched each blob over its own connection, and one network timeout failed the eval legs' stage hook.
