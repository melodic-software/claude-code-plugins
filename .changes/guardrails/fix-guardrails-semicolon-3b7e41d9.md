---
bump: patch
---

### Fixed

- `block-semicolon-chain` allows `;` before a commit, push or pull request command when every earlier command is harmless, such as `echo start; git push` or `git status; git commit -m x`. A failing build, test or `cd` anywhere before the `;` is still refused, and PowerShell keeps its rule.
