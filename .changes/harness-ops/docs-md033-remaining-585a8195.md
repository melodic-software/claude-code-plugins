---
bump: patch
---

### Fixed

- `audit-native-overlap generate` puts bare placeholders such as `<path>` in evidence, reasons and triggers into code spans, so `docs/native-surfaces.md` shows them instead of reading them as raw HTML; the options table escapes `$`.
