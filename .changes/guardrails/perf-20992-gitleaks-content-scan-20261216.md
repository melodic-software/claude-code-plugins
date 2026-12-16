---
bump: patch
---

### Changed

- Run `pre-commit-content` and `pre-push-content` secret and machine-specific path checks through `gitleaks` (`gitleaks-content.toml`), dropping both hooks well under the 3 s hook time budget across all diff sizes while keeping existing rule parity, fail-closed missing-tool handling, anti-bypass enforcement, and binary/`-diff`/merge fallback paths.
