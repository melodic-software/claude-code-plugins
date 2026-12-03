---
bump: patch
---

### Changed

- The pre-commit `format` entry starts pwsh and imports PSScriptAnalyzer while it lists the staged changed lines, instead of after, and converts every path pwsh reads with one `cygpath` call instead of one per path. Formatting output is unchanged.
