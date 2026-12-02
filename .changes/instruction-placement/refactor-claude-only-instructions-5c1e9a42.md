---
bump: patch
---

### Changed

- The `index-check` git hook, `/instruction-placement:check`, `/instruction-placement:setup` and `/instruction-placement:realign` now resolve the index file as the root `AGENTS.md` or `CLAUDE.md` that holds the index marker, before falling back to root `AGENTS.md`, then root `CLAUDE.md`. A repository that keeps the index in `CLAUDE.md` below an `@AGENTS.md` import is checked there, and a realign write updates that block instead of adding a second one to `AGENTS.md`. Repositories with the index in `AGENTS.md` see no change.
