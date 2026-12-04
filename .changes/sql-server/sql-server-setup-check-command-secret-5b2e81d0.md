---
bump: patch
---

### Fixed

- Setup's `check` no longer crashes with `createCommandSecretProvider needs clock` on a config whose credential is a `command` reference; it describes the reference by program and argument count without building a provider.
- Setup's `check` reports a `cacheLastKnownGood` command reference as `last-known-good cache requested (on only when the server has a data dir)` instead of `cache on`, since the server turns the cache off when it has no data dir.
