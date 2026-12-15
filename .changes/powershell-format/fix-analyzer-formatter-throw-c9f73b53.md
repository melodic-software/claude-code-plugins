---
bump: patch
---

### Fixed

- The pre-commit format check no longer fails a commit when PSScriptAnalyzer itself fails on a rule, as `PSUseConsistentWhitespace` does on some pipelines. The other rules still format the added lines, and a notice names the file and the rule that did not finish.
