---
bump: patch
---

### Changed

- `audit` counts the five-survivor threshold per classification pass (one repository under `--full` across several repositories, the file's `survived` entries under `--phase classify`), and the several-repositories section no longer calls for a fresh context.
