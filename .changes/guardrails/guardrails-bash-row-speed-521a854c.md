---
bump: patch
---

### Changed

- The guard dispatcher (`run-guards.sh`) looks jq up on PATH once per call, so each guard's jq check reads bash's hash table instead of searching PATH again. On a Windows host with a long PATH that search cost about 27 ms per guard, 11 times per Bash call. Every verdict is unchanged; `hooks/bash-row-parity.test.sh` pins the Bash, PowerShell and Monitor rows' decisions on 246 payloads (#20556).
