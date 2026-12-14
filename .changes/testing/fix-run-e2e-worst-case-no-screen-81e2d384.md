---
bump: patch
---

### Fixed

- **A worst-case request to `/testing:run-e2e` that names no screen now has an answer.** The run takes the screen the current change or conversation is about and asks when that leaves none or several. With `--unattended` it takes the screens the diff touches and names them in the report, or stops and says so when there are none.
