---
bump: patch
---


### Changed

- The `audit` skill's scripts now find rules in subdirectories and behind symlinks and a project's `.claude/CLAUDE.md`, screen CRLF rules, count mid-line HTML comments and imports that are past the four-hop limit on one route but within it on another, leave out imports that only a repeated route to an already loaded file reaches, list a project rule linked from outside the repository as external because it loads only once approved, and locate the memory directory of a project path that has spaces or underscores.
