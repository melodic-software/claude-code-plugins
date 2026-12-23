---
bump: patch
---

### Changed

- The ecosystem record that `format.sh --resolve` and setup report may be an organization baseline alone. An ecosystem record can have an organization baseline beneath it, `docs/conventions/ecosystems/<ecosystem>.org.yaml`, written by a sync. A key in `<ecosystem>.yaml` wins over it, and a repository with only the org file has a record. With no org file nothing changes. The hooks still never run a record.
