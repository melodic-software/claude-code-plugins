---
bump: patch
---

### Changed

- The deployment map reads a repository with many JSON files much faster, because it now opens only the ones that can hold a deployment template or parameters. The map collectors share one writer for record lists and rows; their output is unchanged.
