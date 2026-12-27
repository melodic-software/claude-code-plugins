---
bump: patch
---

### Changed

- Split the bundled `lib/merge-holds.mjs` into capability modules under `lib/merge-holds/`, keeping its exports, subcommands, exit codes and `eval --stream` operations. An approval does not carry over a change to any of those modules. (#24275)
