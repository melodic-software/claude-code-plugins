---
bump: minor
---

### Changed

- The monitoring lane's signal 13 (lane holds) stays on in the job summary while a burst's holds fill its window, but a run that finds no held run newer than the newest one the previous run saw is record-only: it opens no incident, and its open timer restarts only once `open-hours` pass with no new hold. An incident files on a run where new holds arrive after the signal stayed on past `open-hours`, so a lane must hold at least once every `open-hours` (default 2) to file; one that holds less often stays on in the job summary and files nothing. The newest hold seen and the time new holds last arrived are carried with the signal timers.
- A `pr-not-eligible` broker deny that says the pull request is not open is no longer a signal 3 (throttling) finding; the job summary lists it as logged, not filed.
