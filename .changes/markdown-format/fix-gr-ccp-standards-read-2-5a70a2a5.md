---
bump: patch
---

### Fixed

- A standards `.markdownlint-cli2.jsonc` that can run code was dropped without a word. One line now names the cause and the fix.
- A merged standards `.markdownlint-cli2.jsonc` that extends another file made markdownlint-cli2 stop with an error, because only that one file is exported. The hooks now check without it and one line says so, with the fix.
