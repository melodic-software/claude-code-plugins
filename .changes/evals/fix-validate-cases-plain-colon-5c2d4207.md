---
bump: patch
---

### Fixed

- `/evals:validate` now fails a case whose `case.yaml` or frontmatter holds an unquoted value with a colon followed by whitespace (a space or a tab), which YAML reads as a nested mapping and `claude plugin eval` refuses to load; before, the validator passed it.
