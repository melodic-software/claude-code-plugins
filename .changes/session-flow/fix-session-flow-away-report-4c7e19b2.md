---
bump: patch
---

### Fixed

- `/session-flow:step-away` reports what Workflow agents did: their external actions and auto mode denials are listed with the main session's and its subagents'.
- The away Stop hook counts a change to the task file as progress, so a run that ticks one item without editing the report is held to the items still open.
- The away report's "External actions" list recognizes more write commands (bundled `curl` flags, flags before a `gh` verb, package publishing, container image pushes, `ssh`, `scp` and `sftp`) and says it comes from known command patterns.
- `away.py check` fails "Needs you" when the section holds text but no top-level bullet, such as a numbered list or a plain paragraph.
