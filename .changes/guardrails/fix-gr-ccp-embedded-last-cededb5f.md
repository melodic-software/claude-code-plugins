---
bump: patch
---

### Changed

- The jq programs of `block-cross-domain.sh` and `identity-domains.sh` are in their own files. When one cannot be read, the guard's notice and the setup script name the file and say to reinstall the plugin, and the guard's telemetry records `program-unreadable`.
