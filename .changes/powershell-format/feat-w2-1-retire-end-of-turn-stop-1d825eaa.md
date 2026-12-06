---
bump: major
---

### Removed

- **Breaking:** Removed the `powershell_format_end_of_turn` option, the `Stop` hook row, and the `hooks/` directory. Formatting continues via the git `pre-commit` entry, linting runs in CI, and the session-start prerequisites probe continues via `prerequisites.json`.
