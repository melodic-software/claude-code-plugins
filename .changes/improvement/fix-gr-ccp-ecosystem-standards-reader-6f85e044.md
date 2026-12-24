---
bump: patch
---

### Fixed

- `find` names each recorded ecosystem once: `<ecosystem>.local.yaml` and the organization's record count as layers of the ecosystem, not as ecosystems of their own. The shared ecosystem-resolution text describes the org layer. An ecosystem record can have an organization's record beneath it. It is read from the repository that `standards_repository` names in `docs/conventions/source-control.yaml` on the default branch, in the checkout at `STANDARDS_DIR` or under the `ghq` root, and it is never copied. A key in `<ecosystem>.yaml` wins over it, and a repository whose organization has the only record is configured. Without that name nothing changes.
