---
bump: minor
---

### Added

- The GitHub read module takes its settings from the `github-access` concern: `<home>/github-access.yaml` (team), `<home>/github-access.local.yaml` (personal) and `GHX_<KEY>` in the environment, over the plugin defaults. Keys: `read_wrapper`, `bin`, `state_dir`, `cooldown_file`, `cooldown_default_s`, `cooldown_search_s`, `cooldown_cap_s`, `page_cap`, `log_max_lines`, `log_keep_lines`, `etag_max_age_min`, `etag_max_mib`. `gh-reads.sh --config` lists each value with the layer that set it. An invalid value is named and drops to the default, `read_wrapper`, `bin`, `state_dir` and `cooldown_file` are never taken from the team file, and a personal file tracked by git is ignored, so a committed file cannot pick the executable that runs, and resolved values are cached until a layer file changes.
- `cooldown_file` points every pool's cool-down at one file in the `<until epoch> <tag>` format, so a host whose other tools write that file shares one cool-down; it applies to github.com calls on the logged-in account only, never to another host or a `GH_TOKEN`.
- `lib/gh.sh` reads `read_wrapper` from those settings when neither `GHX_READ_WRAPPER` nor `SOURCE_CONTROL_GH` is set; the default stays plain `gh`.

### Fixed

- `babysit-readiness-gate.sh` given `--extra-self` no longer judges a PR without the user's own login when the `gh api user` lookup fails: it reports `READINESS_UNPROVEN reason=identity-unresolved` (exit 3).
