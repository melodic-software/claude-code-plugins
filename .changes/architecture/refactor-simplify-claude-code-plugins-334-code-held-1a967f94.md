---
bump: patch
---

### Changed

- The Rust and Python manifest readers share one TOML reader, and the config, redaction and record parsers drop repeated code; output is unchanged.
