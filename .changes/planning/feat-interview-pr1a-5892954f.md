---
bump: minor
---

### Changed

- `/planning:interview` no longer dispatches a blind recommender agent for each round: before a round goes out, the session checks each fact a recommendation rests on against the constraint ledger and the project's instruction files, records it on the saved `Basis: verified` line with its source, and changes or withholds a recommendation whose fact fails. Rounds no longer show a `Second view:` line, and `round.sh show` and lightning cards no longer protect one; `Departs from:` stays protected.
- The terminal confirmation recap (`round.sh export-ledger --recap --ledger`) lists outcomes only: Needs your eye (`Q<N> <topic>: ...`), Decided (`<topic>: <answer> (Q<N>)`, a row's topic being its `topic::` tag, else its title up to the first comma, colon or question mark within eight words, never the question text; answers drop who said them, when, and any quoted words), Deferred (`<topic> -> <arbiter>`), Changed after you first saw it (`... (changed from <was>)`), and Terms and ADRs. Self-answered facts and rows marked `decided-by: agent` (which the unattended path now writes on each auto-resolved row) are one count line each naming the ledger, though an agent-decided row that is reopened, hedged, holds an unconfirmed commitment or changed since the first recap keeps its own line; two rows with the same topic and answer keep a line each, and ADR outcomes with no recorded ADR are one line. The page lane's recap is unchanged.
- `/planning:interview` never re-sends a round that waits for the user's reply: a background result or a correction that changes a question re-sends that question alone, in full, marked changed, and any other return gets at most one line; a released held question goes out alone. The interview no longer cites `docs/contracts/async-round-presentation/README.md` as its rule for a waiting round, and states that it does not follow that contract's restate-every-open-item rule there.
- The interview's confirmation follows the new recap parts (Needs your eye, Decided, Deferred, Changed after you first saw it, Out of scope, Terms and ADRs, Next) and drops its Checks part: the register gate and procedure check still run, and a non-zero exit still halts the confirmation. It closes with "Confirm this, or name the Q numbers or topics to change."
- Eval cases follow the new rules: `interview-confirmation-part-order` grades the Decided part and the absence of a Checks part, `interview-final-brief-changes-only` grades one topic line per decision and the changed item under its changed part, and the interview skill's legacy cases 25, 43 and 44 now expect only the changed or released question to be re-sent. New cases `interview-correction-resends-one-question` and `interview-seeded-premise-corrected` cover a one-word correction and a wrong premise caught before round 1 goes out.

### Removed

- The `interview-recommender` agent.
