---
bump: minor
---

### Added

- `scripts/review-verdict.sh` decides an agent-reviewed finding from its two `placement-reviewer` replies: `accepted` only when both are exactly the two-line verdict block for this finding and lens with evidence, `pending` on a valid decline, and `void` for anything malformed or tampered (extra lines, another finding or lens, missing evidence, control or bidi characters).
- `scripts/move-scope-check.sh` fails an applied move when the working tree changed any path beyond the finding's declared source, destination, index file and shim, with a `snapshot` mode so earlier uncommitted moves in a run are not counted.
- `realign` now runs both: the verdict parser decides agent-reviewed acceptance, and the scope check is part of each move's static verification.
