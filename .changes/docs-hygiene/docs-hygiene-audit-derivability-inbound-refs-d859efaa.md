---
bump: patch
---

### Fixed

- `/docs-hygiene:audit-derivability` now searches every tracked file, not only markdown, for inbound references before a `delete` or `convert-to-pointer` verdict. It lists each hit in the verdict block. A hit in a non-markdown file, such as a systemd unit's `Documentation=` line, turns a `delete` verdict provisional.
