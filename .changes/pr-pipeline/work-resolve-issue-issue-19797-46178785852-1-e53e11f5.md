---
bump: minor
---

### Changed

- The monitoring lane's signal 13 (lane holds) stays on in the job summary while a burst's holds fill its window, but a run that finds no held run newer than the newest one the previous run saw is record-only: it opens no incident and restarts the open timer, so only holds that keep arriving in every hourly run past `open-hours` file. The newest hold seen is carried with the signal timers.
- A `pr-not-eligible` broker deny that says the pull request is not open is no longer a signal 3 (throttling) finding; the job summary lists it as logged, not filed.
