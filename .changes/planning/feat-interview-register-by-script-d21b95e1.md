---
bump: minor
---

### Added

- `/planning:interview` keeps its register by script: `round.sh register` appends a saved round's new questions, commitment parts and decided lines (decided ones `answered` with `decided-by: agent`), and `round.sh answer` applies a reply's row changes from a file, each keeping the row grammar the gate grades; the register is never edited by hand.
- `round.sh fmt` fixes in place the round-check failures a script can decide (a missing or repeated `Scope check:` line, emphasis, a bare `Q<N>` the ledger or round names) before `check-round-codes.sh` runs; the check itself stays read-only.
