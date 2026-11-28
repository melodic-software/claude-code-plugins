---
bump: minor
---

### Changed

- `audit-dead-code` (`dead-code-scan.sh`): eliminate per-file `dc_lang_of_path` subshell forks via in-process `dc_lang_of_path_reply`, exclude generic fixture directories (`**/fixtures/**`, `**/__fixtures__/**`, `**/testdata/**`) across all analyzers, and add `--repo <dir>` (alias of `--root`), `--json`, and read-only `--unattended` flags.
