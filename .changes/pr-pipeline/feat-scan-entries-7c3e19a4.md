---
bump: minor
---

### Added

- `lanes.<id>.scans` lists a lane's scan entries, each a source `label`, a `max-open` cap and a one-line `select` rule. `maintenance-scan-architecture` reads it: its one `/improvement:find` run now files `source: improvement-find` candidates from every scan dimension beside the verified `Strong` architecture candidates under `source: architecture-improve`, each entry capped at 5. Its gate counts each entry's open issues and stops `at-cap` only when no entry has room, the prompt offers only the entries with room, and each returned item names its entry's label. `File Findings` caps, dedupes and checks the label per entry, so a missing label stops only its own entry; the security-term drop and the trusted-shape drop still apply to every item. The lane block no longer sets a lane-level `max-open` or `open-label`.
