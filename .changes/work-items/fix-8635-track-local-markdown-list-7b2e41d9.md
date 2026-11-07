---
bump: patch
---

### Fixed

- `/work-items:track` `stats`, `due` and `audit` now name the local-markdown read: `work-item-tracker.sh list-items` with `--label`, never the GitHub aggregation projection or a direct read of the item files. The actions named only the GitHub projection, so runs on a local-markdown binding used it or read `.work-items/*.md` directly ([#8635](https://github.com/melodic-software/claude-code-plugins/issues/8635)).
