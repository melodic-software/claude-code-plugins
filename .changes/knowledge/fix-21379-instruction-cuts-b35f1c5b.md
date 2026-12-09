---
bump: patch
---

### Fixed

- `/knowledge:course-digest` no longer copies a phase checklist under `.work/`; its "Emit checklist" section is now "Work root", with the resolution and visibility gate unchanged. The commands that write under `<work-root>/.work/<slug>/` now create that folder first.
