---
bump: patch
---

### Fixed

- **`setup`: the per-script tool list says `finding-identity.sh validate-record` and `guarded-append` need python3.** Both subcommands exit naming python3 when it is absent (`guarded-append` validates each record first); the line listed only sort.
