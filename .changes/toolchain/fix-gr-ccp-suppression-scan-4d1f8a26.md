---
bump: minor
---

### Added

- `/toolchain:ratchet`: the suppression scanner it vendors finds suppressions of Biome, ty, selene, StyLua, yamllint, hadolint, gosec, ast-grep, typos, editorconfig-checker and flake8, and more spellings of the tools it already read. A count from a newly vendored copy can be higher: record the ceiling again.

### Fixed

- `/toolchain:ratchet` names every file the vendored suppression scanner needs. A copy of `suppression-scan.py` alone stopped with an import error.
