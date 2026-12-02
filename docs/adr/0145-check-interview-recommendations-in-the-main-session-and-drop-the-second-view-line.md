# Check interview recommendations in the main session and drop the second view line

- Status: accepted
- Date: 2026-12-01
- Related: [ADR 0125](0125-set-interview-question-detail-with-one-three-level-key-over-a-full-round-file.md)
  (decision 4, superseded in part here); owner interview on interview efficiency, Q3

## Context

`/planning:interview` dispatched a blind `interview-recommender` agent once per round. It saw each
decision question, its Context facts, the constraint ledger and the settled decisions, but not the
conversation, and its answer became the question's recommendation. When the main session's answer
differed, the round showed it on a `Second view:` line, which ADR 0125 decision 4 listed among the
lines no detail level hides.

A review of recorded interview sessions found the blind answers rarely better than the main
session's: the clearest win was a repository-rule lookup the main session could have run, and the
losses came from the recommender not seeing the conversation. Each dispatch also cost a round's
worth of agent time before the round could go out.

## Decision

The owner chose to remove the recommender (Q3).

1. **The main session checks the facts.** Before a round goes out, the main session greps or reads
   each fact a recommendation rests on and checks it against the constraint ledger and the
   consumer's instruction files (CLAUDE.md, AGENTS.md and the rules they load). Each checked fact
   goes on the saved block's `Basis: verified` line with its source; a fact that fails changes or
   withholds the recommendation before the round is shown.
2. **No second view.** `Second view:` is no longer written, and it leaves the protected labels:
   `round.sh show` drops such a line at `standard` and `minimal` when it follows a dropped field, and
   a lightning card no longer shows it. This supersedes the `Second view:` item of ADR 0125
   decision 4; the rest of that decision stands.
3. **`Departs from:` stays protected.** A recommendation that leaves a settled decision still shows
   one `Departs from:` line at every detail level.

## Alternatives considered

- **(a) Keep the blind recommender.** It guards against the main session anchoring on its own
  framing, but the sessions reviewed show it seldom changed an answer for the better, and its
  losses came from what it could not see. Not chosen (owner, Q3).
- **(b) Keep `Second view:` protected for round files saved before this change.** An old file's
  line then loses protection only at `standard` and `minimal`, where the rest of its field is
  dropped too, and `full` still prints it. Not chosen.

## Consequences

- A round goes out without waiting on an agent dispatch.
- A wrong premise is caught by the main session's own fact check, so that check, not a second
  opinion, is what keeps a recommendation grounded.
- ADR 0125's other protected lines are unchanged.
