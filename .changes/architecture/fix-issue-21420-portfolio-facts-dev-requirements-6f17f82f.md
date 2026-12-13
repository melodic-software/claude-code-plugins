---
bump: patch
---

### Fixed

- `/architecture:map-landscape` no longer drops `requirements*.txt` development dependencies when a `pyproject.toml` exists, and PEP 735 `[dependency-groups]` members now appear in `dev_dependencies`.
