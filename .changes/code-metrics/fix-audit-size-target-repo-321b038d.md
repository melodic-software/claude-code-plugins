---
bump: patch
---

### Fixed

- `audit-size.sh` given paths that all lie in one git repository other than the working directory's measures that repository, as `--repo` would: the report is anchored at its root and reads its configuration. Before, it anchored at the working directory's repository and read that repository's references. The change scope and `--check` from outside the tree being measured still need `--repo`, and the usage text now says so.
