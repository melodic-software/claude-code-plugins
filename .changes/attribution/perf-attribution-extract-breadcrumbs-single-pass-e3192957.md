---
bump: patch
---

### Changed

- **`audit` inventories a whole repository in one pass.** `extract-breadcrumbs.sh` now reads every file in a single `awk` run instead of starting one per directory, and groups files by directory without a `dirname` call per file. Across this repository (9,048 markdown files in 4,843 directories) the run drops from about 52 seconds to under 4, with byte-identical output.
