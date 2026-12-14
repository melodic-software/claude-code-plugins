---
bump: patch
---

### Fixed

- **`orchestrate`: the effort line says what to pass.** The priming addendum labels `${CLAUDE_EFFORT}` as this session's effort and says to pass the level the subtask needs on each unpinned non-fork spawn.
- **`keep-going`: reset-checker exit `0` without a receipt time is handled like exit `1`.** The usage-limit step says it stays provisional until the live re-check confirms it.
- **`keep-going`: the "Active-verification protocol" bullet carries the name other skills cite.** `reconcile`, `handoff` and `reference/off-thread-work.md` refer to it by that name.
- **`workflow`: worker turn and budget caps go in the spawn brief.** The continuation guide no longer names `/session-flow:orchestrate` as the owner of those caps and points at the upstream frontmatter section for `maxTurns`.
- **`handoff`: the phase-boundary owner record cites a current section.** It names the "Phase boundaries" section of `/implementation:implement-dispatch` in place of a removed title.
