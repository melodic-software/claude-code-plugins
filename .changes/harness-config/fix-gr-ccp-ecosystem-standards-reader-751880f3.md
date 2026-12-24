---
bump: minor
---

### Added

- `audit-automation-gaps` lists the commands of the organization's ecosystem records under their ecosystem, and leaves out each one whose key the team file sets. The shared ecosystem-resolution text describes the same layer. An ecosystem record can have an organization's record beneath it. It is read from the repository that `standards_repository` names in `docs/conventions/source-control.yaml` on the default branch, in the checkout at `STANDARDS_DIR` or under the `ghq` root, and it is never copied. A key in `<ecosystem>.yaml` wins over it, and a repository whose organization has the only record is configured. Without that name nothing changes.

### Fixed

- `audit-automation-gaps` reads a recorded command whose key is quoted or has a space before its colon.
