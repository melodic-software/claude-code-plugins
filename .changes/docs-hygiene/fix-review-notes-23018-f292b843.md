---
bump: patch
---

### Fixed

- **`setup`**: `check` prints an empty list as `[]` instead of a blank value. Its text now says what an invalid `verification_skills` entry resolves to, and when no PASS line is printed.
- `reference/config.md` names which skills read `exclude_paths` through a script that warns, and which read it in skill text.

### Removed

- `reference/ecosystem-resolution.md` and `reference/plugin-reconfiguration.md`: no skill reads them since the lint gate and the plugin options left.
