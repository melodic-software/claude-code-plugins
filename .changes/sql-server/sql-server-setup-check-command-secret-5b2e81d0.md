---
bump: patch
---

### Fixed

- Setup's `check` no longer crashes with `createCommandSecretProvider needs clock` on a config whose credential is a `command` reference; it describes the reference by program and argument count without building a provider.
