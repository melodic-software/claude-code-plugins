---
bump: patch
---

### Fixed

- offer a plugin install at interview start only in a session a person attends

  The surface registry withheld install offers only when the run passed
  `--unattended`, a flag the model sets. It now also withholds them unless
  the shared attendance predicate holds (`CLAUDE_CODE_SESSION_ATTENDED=1`
  and no Agent SDK entrypoint), so an unattended run that leaves the flag
  off gets no registry install offer another text could accept.
