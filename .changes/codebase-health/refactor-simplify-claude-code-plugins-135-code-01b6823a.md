---
bump: patch
---

### Changed

- The retired-convention check starts far fewer processes while it reads its manifest. Its output is unchanged.
- The shared settings reader `config-cascade.mjs` is simpler. Behavior is unchanged.
- The repository root check starts fewer processes for paths that are already lower case. Its result is unchanged.
