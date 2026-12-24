---
bump: minor
---

### Added

- `/code-metrics:audit-suppressions` and its `--count` find suppressions of Biome, ty, selene, StyLua, yamllint, hadolint, gosec, ast-grep, typos, editorconfig-checker and flake8, and read Lua, TOML, CSS, SCSS and JSON files. A frozen count can rise: record it again.

### Fixed

- More spellings of the listed tools are found: a ShellCheck directive that also sets `shell=` or `source=`, `NOQA` in any case, Ruff's `ruff: ignore`, `ruff: disable` and `ruff: file-ignore`, `/// @ts-ignore`, `# mypy: ignore-errors`, `# mypy: disable-error-code`, `# pylint: skip-file`, an upper-case markdownlint directive, `markdownlint-configure-file` with a rule switched off, and the Gitleaks allow marker inside a string.
- A wildcard (`all`, a ShellCheck code range, a Biome rule group) names no rule id, so a reason no longer justifies it. The document lists it under `wildcards`, and `--findings` asks to replace it by name.
- A PowerShell path that ends in a backslash, a TOML literal string that does, a regular expression with a backtick, a nested template, a byte order mark, an unmatched backtick in Markdown and a code fence inside an HTML comment no longer hide the directives after them. A directive inside a shell here-document, a Lua long string or another string over several lines is no longer reported.
- An end marker such as `eslint-enable`, or another tool's directive, on the same line is no longer read as the reason.
- `--findings` names a place for the reason that each tool accepts, and the form of the mypy and Pylint directives that can name a rule.
- A very long line is read in linear time.
