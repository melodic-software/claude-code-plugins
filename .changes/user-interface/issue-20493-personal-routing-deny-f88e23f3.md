---
bump: minor
---

### Added

- A personal `routing.deny` in `<home>/user-interface.local.yaml` skips routes for one user on top of the team's deny, such as `Artifact` for someone who keeps pages as local files. It only removes routes: personal `rows` and `disable` stay team-only, `/user-interface:setup check` reports either as an error, and a skipped route names the file that denied it ([#20493](https://github.com/melodic-software/claude-code-plugins/issues/20493)).

### Changed

- `/user-interface:audit` judges against a high craft bar instead of leaning toward flagging, so its posture matches "What earns approval", and a tagged rule's finding takes its tag as severity once the code is confirmed. The write-css always-on rules drop a note about the maintainers' eval process.
