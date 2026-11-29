---
bump: patch
---

### Fixed

- `/corrections:codify` reads an action's own file before running it, so a bare `note` prints the usage line `actions/note.md` defines.
- The seven default-action eval cases that ran on the 10-turn default now allow 15 turns, room for the read of `actions/codify.md`.
