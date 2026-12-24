---
bump: patch
---

### Changed

- The ecosystem record that `lint.sh --resolve` and setup report may be an organization's record alone. An ecosystem record can have an organization's record beneath it. It is read from the repository that `standards_repository` names in `docs/conventions/source-control.yaml` on the default branch, in the checkout at `STANDARDS_DIR` or under the `ghq` root, and it is never copied. A key in `<ecosystem>.yaml` wins over it, and a repository whose organization has the only record is configured. Without that name nothing changes. The git-hook entry still never runs a record.
