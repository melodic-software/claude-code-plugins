---
bump: patch
---

### Fixed

- `/corrections:codify` ends the report at the count when section 1 stops below the threshold, instead of going on to a classification or a likely rung.
- A codify build hand-off names the tool the repository runs, read from its config, rather than "the repository's own library".
