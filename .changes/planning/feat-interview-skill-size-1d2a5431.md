---
bump: minor
---

### Added

- `round.sh init` creates the interview ledger and claims the topic with an `## Owner session` line; a
  run that finds another live session's claim defers and offers `take it over` instead of writing.
- Two eval cases: the scripted round step and the topic claim.

### Changed

- Interview rounds no longer print a per-round `Wayfind:` line: `scope-check` and `next-id --round`
  take no `--rounds-dir` and write no `## Round counts` record.
- The interview skill is split by when a run needs each rule: SKILL.md is under 25,000 characters, and
  `context/lane-terminal.md`, `replies.md`, `confirm.md` and `domain.md` are read at fixed steps.
- `check-round-codes.sh` prints one `fix=` hint per failure kind.
