---
bump: minor
---

### Added

- The provisioning step at worktree creation reads `install` entries from the organization's ecosystem records too. An entry counts only while no team or personal file of that ecosystem sets the key that holds it (`requires.<command>` or `gates`). A repository that clears the record's only `install` entry gets no install, not the root lockfile. An ecosystem record can have an organization's record beneath it. It is read from the repository that `standards_repository` names in `docs/conventions/source-control.yaml` on the default branch, in the checkout at `STANDARDS_DIR` or under the `ghq` root, and it is never copied. A key in `<ecosystem>.yaml` wins over it, and a repository whose organization has the only record is configured. Without that name nothing changes.
