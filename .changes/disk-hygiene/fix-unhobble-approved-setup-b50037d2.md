---
bump: major
---

### Removed

- **Breaking:** `/disk-hygiene:setup apply`. It wrote nothing and only repeated the advice from `check`. Run `/disk-hygiene:setup` or `/disk-hygiene:setup check`, which now names the fix for each FAIL. Setup still writes no `disk-hygiene.yaml`: that policy file is optional and has no sensible default content.
