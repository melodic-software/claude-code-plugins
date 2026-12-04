---
bump: patch
---

### Changed

- Migrate all guardrails hooks, git-hooks assets, and dispatcher from monolithic `hooks/hook-utils.sh` to focused `hook-{json,path,git,shell-words,bash-parse,stdin,file-path,output,telemetry,git-parse}.sh` modules, fix `HOOK_BPS_PARSES` / extglob soft-mode handling and `sudo` flag handling, and remove `hooks/hook-utils.sh` (#20855).
