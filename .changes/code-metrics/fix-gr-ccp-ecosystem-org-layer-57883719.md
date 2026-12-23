---
bump: minor
---

### Added

- Language detection reads an org layer for `globs` and `enabled`. An ecosystem record can have an organization baseline beneath it, `docs/conventions/ecosystems/<ecosystem>.org.yaml`, written by a sync. A key in `<ecosystem>.yaml` wins over it, and a repository with only the org file has a record. With no org file nothing changes. `/code-metrics:setup check` lists the org file under its language.
