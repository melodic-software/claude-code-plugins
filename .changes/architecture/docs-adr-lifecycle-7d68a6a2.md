---
bump: minor
---

### Changed

- **`/architecture:adr` keeps only current records.** `actions/record.md` now holds the one life cycle: a decision that stands but whose text is stale is rewritten in place under its own number; a decision that changes, in whole or in part, gets one new record for the whole and the old one is retired, in place of a superseded-in-part status; and several records of one decision become one.
- `audit` also judges records already marked superseded, retired or amended (it skips wholly superseded ones only under `adr_retirement: supersede`), adds "Already retired", "Same decision" and "Stale text" verdicts, and a reason "stated elsewhere" must name a live file that is not itself a retire candidate. `prune` handles rewrites too, and still asks record by record.
- Retiring a record also finds tests and checks that read it or require numbering without gaps, searches sibling repositories, and moves a reason found nowhere else to a live file first.
- A record is two to four sentences plus one line per option: it copies the headings of existing records, never their length.

### Removed

- The bundled ADR template has no status line, and `/architecture:adr` no longer proposes a git-history note in the ADR folder.
