---
bump: patch
---

### Changed

- Migrate `hooks/test-scan.sh` and `hooks/test-weaken.sh` from monolithic `hooks/hook-utils.sh` to focused `hook-{json,path,git,stdin,file-path,output,telemetry,lifecycle}.sh` modules, restore `HOOK_STDIN_READ_TIMEOUT_MIN_MICROS` readonly in `hook-stdin.sh`, and remove `hooks/hook-utils.sh` (#20855).
