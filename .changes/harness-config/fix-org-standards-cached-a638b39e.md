---
bump: patch
---

### Fixed

- `scripts/org-standards.sh dir|index|guidance --cached` reads only the cached org checkout, never fetching it; with no cached copy it exits 4 and says to run without `--cached`.
