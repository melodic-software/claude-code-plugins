---
bump: minor
---

### Added

- `/toolchain:check`, `/toolchain:lint` and `/toolchain:setup` read an org layer. An ecosystem record can have an organization's record beneath it. It is read from the repository that `standards_repository` names in `docs/conventions/source-control.yaml` on the default branch, in the checkout at `STANDARDS_DIR` or under the `ghq` root, and it is never copied. A key in `<ecosystem>.yaml` wins over it, and a repository whose organization has the only record is configured. Without that name nothing changes. A list is replaced whole; `requires` merges per command. An organization's record covers an ecosystem only while the repository has a file its `globs` match. When a named standards repository has no checkout, one line gives the command that adds it. `/toolchain:setup apply` writes only the keys that differ from the organization's record, and a `--propose-records` draft holds only the keys that record leaves out: `lane-record.mjs` refuses `globs` or a command that it sets.
