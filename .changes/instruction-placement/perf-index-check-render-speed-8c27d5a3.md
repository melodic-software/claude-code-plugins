---
bump: patch
---

### Changed

- `render-index.sh` reads every rule's `paths:` in one `awk` run and finds titles, headings and real paths with shell builtins, so the pre-commit `index-check` entry no longer starts several processes per indexed file; on Windows a commit touching the indexed file drops from about 3.5 to about 1 second. The rendered index is unchanged.
