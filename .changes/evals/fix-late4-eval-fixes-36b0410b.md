---
bump: patch
---

### Changed

- `/evals:plugin-eval` asks for the Claude Code version and OS beside the plugin path when it cannot check the machine itself, and its do-not-promote line for an open spot-read says to fix a grader whose verdict disagrees with the output, then rerun.
- `/evals:plugin-eval` says to rerun a renamed copy when a plugin directory named `evals` causes a denied read, instead of always moving the fact into `SKILL.md`.
