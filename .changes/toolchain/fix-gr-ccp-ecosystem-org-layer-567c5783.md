---
bump: minor
---

### Added

- `/toolchain:check`, `/toolchain:lint` and `/toolchain:setup` read an org layer. An ecosystem record can have an organization baseline beneath it, `docs/conventions/ecosystems/<ecosystem>.org.yaml`, written by a sync. A key in `<ecosystem>.yaml` wins over it, and a repository with only the org file has a record. With no org file nothing changes. A list is replaced whole; `requires` merges per command. `/toolchain:setup apply` writes only the keys that differ from the org file and never edits it, and a `--propose-records` draft beside an org file holds only the keys the org file leaves out: `lane-record.mjs` refuses `globs` or a command that the org file sets. It reads an org file that does not parse as absent, as the other steps do.
