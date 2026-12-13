---
bump: patch
---

### Fixed

- behavior-probes: `probe.py validate` now checks `records.md` against its unconditional expiry. It fails on a record last run before the expiry version, or any record once the expiry date has passed, that has no **Expired** line, and on an **Expired** line left on a current record whose cases all passed ([#21448](https://github.com/melodic-software/claude-code-plugins/issues/21448)).
