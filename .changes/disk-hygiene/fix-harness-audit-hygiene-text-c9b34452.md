---
bump: patch
---

### Changed

- `/disk-hygiene:audit` takes 'audit this directory'; `/disk-hygiene:clean` is described by the cleanup it does and sends report-only requests to audit.
- Deeper scans run in the session instead of in subagents that only ran commands, ownership checks stop at the first owner for an entry that stays, and neither skill reads the whole safety model before it needs a section.
- `/disk-hygiene:setup` reads only the shipped file each probe names, not the whole clean skill.
