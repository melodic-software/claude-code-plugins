---
bump: patch
---

### Changed

- Migrate all source-control hooks and helper scripts from monolithic `hooks/hook-utils.sh` to focused `hook-{json,git,shell-words,bash-parse,stdin,output,telemetry,git-parse}.sh` modules, pick up `sudo`, `hook-stdin.sh` readonly, and soft-mode fixes, and remove `hooks/hook-utils.sh` (#20855).
