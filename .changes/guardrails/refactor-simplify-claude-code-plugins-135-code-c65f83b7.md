---
bump: patch
---

### Changed

- The retired-convention check starts far fewer processes while it reads its manifest. Its output is unchanged.
- The hook launcher starts faster because it loads Node's crypto module only when a hook needs it.
