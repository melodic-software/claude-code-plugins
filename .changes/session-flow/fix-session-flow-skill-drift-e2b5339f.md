---
bump: patch
---

### Fixed

- `/session-flow:orchestrate` labels the rendered effort level as this session's effort and again says to pass the level the subtask needs on each unpinned non-fork spawn.
- `/session-flow:keep-going` says to treat exit `0` of the reset checker like exit `1` when no receipt time is known, and its "Active-verification protocol" bullet has the name that `reconcile`, `handoff` and `reference/off-thread-work.md` cite.
- `/session-flow:workflow` no longer names `/session-flow:orchestrate` as the owner of worker turn and budget caps, and says to state any cap in the worker's spawn brief.
- `/session-flow:orchestrate`, `/session-flow:audit-sessions` and `/session-flow:continue-in-background` say that the contract documents they cite are in the marketplace repository.
- The phase-boundary owner record in `/session-flow:handoff` cites the current section titles of `/implementation:implement-dispatch`.
