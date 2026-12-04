---
bump: minor
---

### Added

- `round.sh init` claims an interview topic for one session, and another session's interview defers instead of overwriting the ledger.

### Changed

- `/planning:interview` is split again into a hub and spokes that load at fixed steps; "wrap up" sends the full confirmation and the Brief's rethink-or-accept line is kept.
- "spec this" now reads as a fuzzy request that starts the interview, not as a request to write the Brief directly.

### Removed

- The interview header's `Wayfind:` line, and `--rounds-dir` from `round.sh scope-check` and `next-id`, which no longer write `## Round counts`.

### Fixed

- A contradiction between two answered questions is always asked as one numbered question naming both, even after "wrap up"; "nothing to add" no longer counts as "wrap up".
- `/planning:interview` reads its round-1 files in one parallel batch, so fewer interviews run out of turns before round 1 is asked.
- `round.sh init` refuses a symlinked ledger or lock file instead of writing through it.
