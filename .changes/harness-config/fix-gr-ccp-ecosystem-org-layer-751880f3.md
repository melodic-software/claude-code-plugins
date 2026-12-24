---
bump: minor
---

### Added

- `audit-automation-gaps` lists the commands of an organization baseline, `docs/conventions/ecosystems/<ecosystem>.org.yaml`, under its ecosystem, and leaves out each one whose key the team file sets. The shared ecosystem-resolution text describes the same layer. With no org file nothing changes.

### Fixed

- `audit-automation-gaps` reads a recorded command whose key is quoted or has a space before its colon.
