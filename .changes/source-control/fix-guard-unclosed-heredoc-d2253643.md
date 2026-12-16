---
bump: patch
---

### Fixed

- The shared Bash command reader refuses a here-doc with no closing delimiter line on every shfmt version, so hooks that read commands through it no longer accept such a command on shfmt v3.15.0.
