---
bump: minor
---

### Added

- `scripts/check-rule-globs.sh`, and with it the `glob-check` pre-commit entry and the `rule-globs` CI gate, fails on a `.claude/rules/` file whose front matter scopes it with `globs`, `applyTo`, `alwaysApply` or `path` and has no `paths`, naming the file, line and key, and on front matter that does not parse, naming the file. Claude Code reads only `paths` and ignores front matter it cannot parse, so either rule loads in every session. A defect already present on the base passes, as a pre-existing invalid glob does. `description` stays allowed.

### Changed

- The front matter screen moved from `scripts/lib/discover.sh` to the shared `scripts/lib/rule-frontmatter.awk`, which the `glob-check` entry now installs beside its other assets; `glob-tools.sh rules` output is unchanged.
