---
bump: patch
---

### Changed

- The markdown and shell focus areas of `/code-tidying:tidy` read the lint, format and test commands of an organization baseline too. An ecosystem record can have an organization baseline beneath it, `docs/conventions/ecosystems/<ecosystem>.org.yaml`, written by a sync. A key in `<ecosystem>.yaml` wins over it, and a repository with only the org file has a record. With no org file nothing changes.
