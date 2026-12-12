---
bump: patch
---

### Fixed

- `prerequisites.json` now names every skill and hook that runs `python3` and every skill that runs `gh`, and says what each does without it. `gh` no longer lists `/session-flow:recall`, which reads closed pull requests through `/source-control:pull-request`. `/session-flow:setup` names every key the schema and `reference/config.md` list (`verification`, `verification_skills`, `compact_focus_enabled`, `resume_context_enabled`, `agent_brief_check_enabled`, `observer`, `native_suggestions`, `extra_concern_dirs`), the skill or hook that reads each, and which keys the operator edits by hand ([#21720](https://github.com/melodic-software/claude-code-plugins/issues/21720)).
