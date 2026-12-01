---
bump: minor
---

### Changed

- `/planning:interview` no longer dispatches a blind recommender agent for each round: before a round goes out, the session checks each fact a recommendation rests on against the constraint ledger and the project's instruction files, records it on the saved `Basis: verified` line with its source, and changes or withholds a recommendation whose fact fails. Rounds no longer show a `Second view:` line, and `round.sh show` and lightning cards no longer protect one; `Departs from:` stays protected.
- The terminal confirmation recap (`round.sh export-ledger --recap --ledger`) lists outcomes only: Needs your eye (`Q<N> <topic>: ...`), Decided (`<topic>: <answer> (Q<N>)`, a row's topic being its `topic::` tag or its title's first six words, never the question text), Deferred (`<topic> -> <arbiter>`), Changed after you first saw it (`... (changed from <was>)`), and Terms and ADRs. Self-answered facts and rows marked `decided-by: agent` are one count line each naming the ledger, and ADR outcomes with no recorded ADR are one line. The page lane's recap is unchanged.

### Removed

- The `interview-recommender` agent.
