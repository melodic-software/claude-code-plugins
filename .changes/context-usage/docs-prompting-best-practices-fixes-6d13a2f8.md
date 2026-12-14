---
bump: patch
---

### Changed

- **`setup`: explains why it reads named files instead of searching the plugin directory.** A search passed the deeply nested plugin cache path can fail to start on some hosts, while reading a named file still works.
