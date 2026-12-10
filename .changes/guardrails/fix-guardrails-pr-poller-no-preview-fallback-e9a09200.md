---
bump: patch
---

### Fixed

- The `block-pr-poller` refusals name a wait that works without the GitHub Event Streams preview: when `gh event listen` fails with "not enabled for this account", run `gh run watch <run-id> --exit-status` in the background and read the checks, labels and review threads once when it ends.
