---
bump: minor
---

### Added

- Language detection reads an org layer for `globs` and `enabled`. An ecosystem record can have an organization's record beneath it. It is read from the repository that `standards_repository` names in `docs/conventions/source-control.yaml` on the default branch, in the checkout at `STANDARDS_DIR` or under the `ghq` root, and it is never copied. A key in `<ecosystem>.yaml` wins over it, and a repository whose organization has the only record is configured. Without that name nothing changes. `/code-metrics:setup check` lists the organization's record under its language.
