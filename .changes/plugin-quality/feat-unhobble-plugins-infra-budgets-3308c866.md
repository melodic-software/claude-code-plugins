---
bump: patch
---

### Changed

- Switch `auditor` from `model: opus` to `model: inherit`. `/plugin-quality:audit` passes `model: opus` when the session runs on a weaker model, so an audit still runs at `opus` or stronger and a stronger session is not capped.
- Read a packet file back only when a formatter notice fires for it, since `markdown-format` now skips plugin data paths. The packet contract says that a silent third-party formatter's first rewrite goes undetected.
