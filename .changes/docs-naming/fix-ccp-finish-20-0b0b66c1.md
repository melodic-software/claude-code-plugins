---
bump: patch
---

### Changed

- Finding and moving badly named files works for names with accented letters, colons and other unusual characters, and on machines where `jq` prints Windows line endings. A regenerate command that no program or file provides is always reported, and reading the settings starts far fewer processes.
