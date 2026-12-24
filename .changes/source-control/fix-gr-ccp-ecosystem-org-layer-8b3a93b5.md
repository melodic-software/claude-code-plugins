---
bump: minor
---

### Added

- The provisioning step at worktree creation reads `install` entries from an organization baseline, `docs/conventions/ecosystems/<ecosystem>.org.yaml`. An entry counts only while no team or personal file of that ecosystem sets the key that holds it (`requires.<command>` or `gates`). A repository that clears the org file's only `install` entry gets no install, not the root lockfile. With no org file nothing changes.
