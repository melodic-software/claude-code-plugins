---
bump: patch
---

### Changed

- The retired-convention check starts far fewer processes while it reads its manifest. Its output is unchanged.
- The shared settings reader `config-cascade.mjs` is simpler. Behavior is unchanged.
- Fetching upstream docs pages starts fewer processes and reads the page index once per run. The results are unchanged.
