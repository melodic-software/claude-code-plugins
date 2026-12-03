---
bump: minor
---

### Changed

- `/planning:interview` is split into a hub and spokes again, with fixes for the cases its last post-merge eval lost or left below the bar: the ADR handoff reads `domain_docs` first and never calls `/architecture:adr` when it is off, and under `auto` runs before the restatement instead of being offered; round 1 is written only after its format files are read, with the problem line first; the coverage prompt, the intent question's title and the lightning title line have fixed shapes; terms are checked when a round is written; and a correction re-sends only the changed question.
