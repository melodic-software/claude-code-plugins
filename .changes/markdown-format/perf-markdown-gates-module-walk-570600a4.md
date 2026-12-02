---
bump: patch
---

### Fixed

- The pre-commit format entry and the lint entry no longer follow a Markdown file named in a JSON or YAML markdownlint config (a `filter`, `ignores` or `globs` entry) as a module: `markdownlint-cli2` never loads one, and walking such a file and every path it mentions cost about a minute per commit in a large repository. A Markdown file a JavaScript module requires is still collected and pinned.
