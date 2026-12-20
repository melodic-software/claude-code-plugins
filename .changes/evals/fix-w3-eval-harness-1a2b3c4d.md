---
bump: patch
---

### Fixed

- Treat a with-arm denied read-only Bash command under the plugin directory as a warning in `run-validity.py` when a later `Read` call in the same trace succeeds on every read file path.
