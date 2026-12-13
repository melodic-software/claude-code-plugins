---
bump: patch
---

### Fixed

- **`setup`: the config template writes `verification: light`, the documented default.** Its comment
  already said the default is `light`, but the value it wrote was still `standard`, so accepting the
  template's defaults raised the level and added the Phase 4 classification subagent to every audit.
