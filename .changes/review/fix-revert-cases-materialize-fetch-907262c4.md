---
bump: patch
---

### Fixed

- `revert-cases.sh materialize` now fetches every case's blobs in one batch in a blobless clone or checkout, including those made by actions/checkout, and retries that fetch up to 3 times. Before, current git left the setting it looked for unset, so it fetched each blob over its own connection, and one intermittent network timeout failed the eval legs' stage hook.
