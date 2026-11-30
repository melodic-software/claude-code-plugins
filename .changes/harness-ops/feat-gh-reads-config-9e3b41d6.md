---
bump: minor
---

### Added

- The shared GitHub read module carried in `lib/` takes its settings from the `github-access` concern (team, personal and `GHX_<KEY>` layers over the plugin defaults), lists them with `gh-reads.sh --config`, and can point every pool's cool-down at one file through `cooldown_file`.
