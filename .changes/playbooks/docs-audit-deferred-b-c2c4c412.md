---
bump: patch
---

### Fixed

- `/playbooks:repo-sweep` `plan` and `next` name their script and catalog paths through `<skill-dir>`, which `SKILL.md` now renders, instead of a substitution variable that does not resolve in a procedure file.
