---
bump: patch
---

### Fixed

- `interview`: drop the obsolete `/reload-plugins` instruction after `offers[].install`, since Claude Code now loads plugins installed via `claude plugin install` into an open session automatically (#21093).
