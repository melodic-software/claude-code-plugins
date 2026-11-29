---
bump: patch
---

### Changed

- `/corrections:codify` splits into a router `SKILL.md` and `actions/codify.md`. The default action's sections 1-6 and its Report moved to `actions/codify.md`, read on demand like the other actions, so `SKILL.md` drops from about 4,996 to about 2,424 of its 5,000 router tokens and keeps the settings reader, whose options render only there. "Section N" anywhere in the skill means that file's section N.

### Fixed

- A codify build hand-off names the tool the repository runs, which codify reads from the repository's config itself, rather than telling the builder to read the config first.
