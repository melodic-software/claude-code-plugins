---
bump: patch
---

### Fixed

- The compact-focus and resume-context hooks read `compact_focus_enabled` and `resume_context_enabled` from the convention home a repository names in `AGENTS.md` or `CLAUDE.md` (`docs/conventions` when it names none or declined one), and a settings file that is not UTF-8 leaves them at your own value or the default.
- `lane_leg_messages.py` prints any character on Windows, and `dispatches.py` prints its error envelope when the store folder cannot be searched.
- The resume and hop eval harnesses seed transcripts where Claude Code reads them, keep seeds the same in every checkout, and record a run with missing or unusable CLI output instead of stopping.
