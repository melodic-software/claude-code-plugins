---
bump: patch
---

### Fixed

- The pre-commit format entry and the lint entry link fewer files into their mirror. From a `package.json` reached by resolving a package directory, the mirror scan follows only `main`, the file loading the directory runs; it reads the whole file when a file names the `package.json` directly, or when it has an `exports` or `imports` map, a `customRules`, `markdownItPlugins` or `outputFormatters` key, a `\u` escape or an escaped `main`. A plain JSON or YAML markdownlint config's named files are read further only when they are JSON, YAML, TOML, JavaScript or extensionless; other files it names are linked unread. The trust scan still reads every `package.json` whole, and now refuses as soon as it queues a 65th file instead of reading 64 first. In a dotfiles repository the format entry fell from about 118 s to about 7 s per commit.
