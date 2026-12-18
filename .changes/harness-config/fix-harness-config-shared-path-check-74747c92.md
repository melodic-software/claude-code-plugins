---
bump: patch
---

### Fixed

- Hardening: `audit` uses one rule for which paths it does not look up, shared by `audit-engine.sh`, `check-hook-coverage.sh` and `check-plugin-drift.sh`. On Windows the rule recognizes more ways to write a network path and covers the hook files a plugin's manifest names. On macOS a `/net` or `/Network/Servers` path, and on Linux a `/net` path, now counts as a network path too, since autofs mounts a host named there, and so does a path through a link to the root: `/proc/<any>/root` or `/proc/<any>/cwd` on Linux, `/net` or `/Network/Servers` under `/Volumes/<any>` or `/System/Volumes/<any>` on macOS. A relative path is judged from both the folder as written and the folder it resolves to. A path it does not look up is reported as not checked, as before.
- On Windows, `audit` reads a marketplace, plugin or MCP server whose name starts with a slash.
- Hardening: the hook inventory table from `check-hook-coverage.sh` shows each control or format character as `?`, as `audit-engine.sh` does, and the run exits 2 if the table cannot be printed. The `--json` output is unchanged.
- On Windows, `check-hook-coverage.sh` finds a plugin installed for this project when the project folder is given in Git Bash form such as `/c/repo`: it converts the folder to the drive-letter form the plugin registry records, such as `C:\repo`, whatever the drive letter's case.
- `audit-pass` refuses a row to append whose `attempt.ordinal` is below 1, as its finding-identity reference now states.
- `check-plugin-drift.sh` reads a directory marketplace at `/` from `/`, not from the project folder.
- The README states that the scripts need `jq` 1.6 or later.
