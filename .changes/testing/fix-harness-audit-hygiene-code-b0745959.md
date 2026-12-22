---
bump: patch
---

### Changed

- The fix-until-green workflow's fallback verifier runs at `medium` effort, as `/multi-agent:route` routes it.
- `--persist-findings` steps now name the sections of the bundled producer contract to read, so a run reads about 7 KB of it instead of the whole 157 KB file.
