---
bump: patch
---

### Fixed

- `/work-items:track` `stats`, `due` and `audit` now say how to read a local-markdown store: `stats` counts `work-item-tracker.sh list-items` rows per `--label`, leaving out open container parents, and `due` and `audit` read each listed item's body from its file, since `list-items` returns none. The actions named only the GitHub projection.
