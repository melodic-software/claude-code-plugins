---
bump: patch
---

### Changed

- Without the `toolchain` plugin, `/verification:confirm` reads `opt-in` and `requires` from the layered record. An ecosystem record can have an organization baseline beneath it, `docs/conventions/ecosystems/<ecosystem>.org.yaml`, written by a sync. A key in `<ecosystem>.yaml` wins over it, and a repository with only the org file has a record. With no org file nothing changes.
