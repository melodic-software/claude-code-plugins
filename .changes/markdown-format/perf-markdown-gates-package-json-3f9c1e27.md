---
bump: patch
---

### Fixed

- The pre-commit format entry and the lint entry no longer follow every path a `package.json` names: from a `package.json` reached by resolving a package directory, the module scan follows only `main`, the file loading the directory runs. It reads the whole file when a file names the `package.json` directly, or when it has an `exports` map, a `customRules`, `markdownItPlugins` or `outputFormatters` key, a `\u` escape or an escaped `main`. A plain JSON or YAML markdownlint config's named files are read further only when they are JSON, YAML, TOML, JavaScript or extensionless; other files it names are pinned unread. A trust scan that must pass the 64-file bound now refuses as soon as it queues the 65th file instead of reading 64 first. In a dotfiles repository the format entry fell from about 150 s to about 7 s per commit.
