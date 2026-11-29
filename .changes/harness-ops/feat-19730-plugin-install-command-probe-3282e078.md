---
bump: patch
---

### Fixed

- `plugins` reset `clean` reads the `claude plugin install --json` result line instead of the last output line, so a command-source plugin shows its declared command and asks before reinstalling instead of being counted as a failure.
