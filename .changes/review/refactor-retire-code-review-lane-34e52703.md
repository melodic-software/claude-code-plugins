---
bump: major
---

### Removed

- **BREAKING: the `code-review` skill of the `review` plugin is gone**, with its record of the bundled `code-review` skill. It held the rules for a CI wrapper that no longer exists. To review a pull request, use `/review:quality-gate pr` or Claude Code's bundled `/code-review <pr>`. A CI workflow that starts it must call another reviewer before it takes this version: copy the skill from the last 13.x release if you depend on it. `/review:security-review` stays.
- **BREAKING: the `ecosystem-specialist` agent is gone.** `/toolchain:check` runs a repository's declared build, test and lint commands from the same `docs/conventions/ecosystems/` files. Without the `toolchain` plugin, run your project's own commands. Its saved memory under `agent-memory/review-ecosystem-specialist/` is no longer read; delete it when you like.

### Changed

- `/review:quality-gate` and `/review:fanout` point to `/toolchain:check` for builds and tests, and pass it their changed files so a stacked branch is checked against its own base.
