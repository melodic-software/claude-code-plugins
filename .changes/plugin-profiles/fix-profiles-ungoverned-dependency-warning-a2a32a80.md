---
bump: patch
---

### Fixed

- **Apply warns when a member's dependency is left off.** When a plugin the profile switches on depends on an installed plugin from a marketplace the profile does not name, and that dependency is off, the apply preview (and `--dry-run`, with `dependenciesOff` in `--json`) names it, the member that needs it, and how to turn it on. Apply still leaves that plugin alone.
