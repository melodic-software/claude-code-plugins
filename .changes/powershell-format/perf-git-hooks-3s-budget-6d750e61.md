---
bump: minor
---

### Changed

- The pre-commit `format` entry formats only the lines a commit adds (`Invoke-Formatter -Range`, inside the top-level statements that hold them), so lines the commit leaves alone keep their bytes.
- The pre-commit `lint` entry is removed: a whole-file `Invoke-ScriptAnalyzer` run of a large script took longer than a git hook job's 3 s budget. Linting runs in CI and in the opt-in end-of-turn check, which still uses the `lint` script. The `format` entry no longer lints or caches a lint result.
- The remote `powershell-format-remote-format` job runs only when the commit stages a `.ps1`, `.psm1` or `.psd1` file.
