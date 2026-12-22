---
bump: minor
---

### Changed

- `lookup`: when Context7 does not cover a question or its quota is used up, it reads the library's official docs or source before answering from training knowledge, and it stops when a reworded query returns nothing new instead of after three commands.
