---
bump: minor
---

### Changed

- `/planning:interview` is split again into a hub and spokes that load at fixed steps; "wrap up" sends the full confirmation and the Brief's rethink-or-accept line is kept.

### Fixed

- A contradiction between two answered questions is always asked as one numbered question naming both, even after "wrap up"; "nothing to add" no longer counts as "wrap up".
- `/planning:interview` reads its round-1 files in one parallel batch, so fewer interviews run out of turns before round 1 is asked.
