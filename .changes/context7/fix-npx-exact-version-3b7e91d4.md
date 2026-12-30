---
bump: patch
---

### Fixed

- `/context7:lookup` without an installed `ctx7` CLI now runs `npx --yes ctx7@0.13.9` instead of `npx ctx7@latest`. It also works where npm is set to refuse an unconfirmed download (`yes=false` in `.npmrc`), and it runs a known version instead of whatever was published last.
