---
bump: minor
---

### Added

- `away.py stale` lists the entries under the plugin data directory's `away/` folder that no hook acts on: a folder with no state, an expired absence, or an ended or delivered one untouched for over a day. Each line shows the session id, status, age and reason. `stale --clear --yes` removes them and keeps each report under `away-reports/`. Without `--yes` nothing is cleared and the command exits 1. `/session-flow:step-away stale` runs the listing and clears only after the person says yes.

### Changed

- An active absence whose report-by time passed more than a day ago counts as expired. The away hooks' node gate starts no process for it, and `away.py hook` decides nothing for it, the same as for a session with no away state. No hook deletes the state. A live absence's decisions are unchanged.
