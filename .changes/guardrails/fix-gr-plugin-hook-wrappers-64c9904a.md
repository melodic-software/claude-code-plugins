---
bump: minor
---

### Changed

- The git-hook check library, the content scans, the commit message check and the convention pattern resolver are exact copies of the standards files. `check-lib.sh` only adds `SKIP_PLUGIN_GIT_HOOKS`. An installed hook copy reports `stale` until it is refreshed.
- `pre-push-content` no longer reads `checks.guardrails.pre-push-content.declined` or `checks.git-hooks.declined` itself, so a repository or lefthook copy always scans. The machine-wide dispatcher still reads both keys.
- A push to a remote without a known default branch is scanned instead of being skipped with a notice. Commits that `origin`, or another remote with a known default branch, already holds are not scanned again.
- `STANDARDS_DIR` stands for `melodic-software/standards` only. A lefthook checkout is read only when its `origin` is the repository that `standards_repository` names, and a checkout without the convention file is reported.
- `automation.json` is the first source of the commit subject and pull request title patterns.
- The convention guard resolves only the pattern that a command needs, so a commit without a cached pattern still costs seven processes.
- The convention guard reads its cached pattern again when `automation.json` or the origin of a lefthook checkout changes.
- The commit message check says how to set a pattern for one repository when the refused pattern comes from the standards repository, and that loosening a pattern is not a fix.

### Added

- The secret scan finds Anthropic OAuth tokens.
