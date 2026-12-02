---
bump: patch
---

### Fixed

- The pre-commit format entry and the lint entry no longer read a Markdown file for further paths when it is named in a JSON or YAML markdownlint config that names no `customRules`, `markdownItPlugins` or `outputFormatters` key. Walking such files and every path they mention cost about a minute per commit in a large repository. The file itself is still pinned. Everything a code-capable config, a JavaScript module or a `package.json` reaches is still read. Any such file written as JavaScript, whatever its extension (`.md` and `.yaml` included), is now checked as JavaScript. A file the trust check refuses no longer stops the mirror from linking the modules after it.
