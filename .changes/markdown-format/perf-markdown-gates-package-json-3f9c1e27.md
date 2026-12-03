---
bump: patch
---

### Fixed

- The pre-commit format entry and the lint entry no longer follow every path a `package.json` names: from a `package.json` the module scan follows only `main`, the file loading the package directory runs, and reads the whole file only when it has an `exports` map, a `\u` escape or an escaped `main`. A plain JSON or YAML markdownlint config's named files are read further only when they are JSON, YAML, TOML, JavaScript or extensionless; other files it names are pinned unread. A trust scan that must pass the 64-file bound now refuses as soon as it queues the 65th file instead of reading 64 first. In a dotfiles repository the format entry fell from about 150 s to about 7 s per commit.
