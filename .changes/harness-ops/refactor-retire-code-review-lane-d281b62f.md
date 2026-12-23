---
bump: patch
---

### Fixed

- `/harness-ops:audit-native-overlap` seeds the bundled `code-review` pair with `/review:quality-gate`. The skill it named before is retired, so every audit would have offered a pair with no component.
