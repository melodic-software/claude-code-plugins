---
bump: patch
---

### Changed

- The markdown and shell focus areas of `/code-tidying:tidy` read the lint, format and test commands of the organization's record too. An ecosystem record can have an organization's record beneath it. It is read from the repository that `standards_repository` names in `docs/conventions/source-control.yaml` on the default branch, in the checkout at `STANDARDS_DIR` or under the `ghq` root, and it is never copied. A key in `<ecosystem>.yaml` wins over it, and a repository whose organization has the only record is configured. Without that name nothing changes.
