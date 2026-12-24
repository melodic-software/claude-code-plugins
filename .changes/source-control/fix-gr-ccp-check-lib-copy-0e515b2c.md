---
bump: patch
---

### Fixed

- When a helper file of the commit convention resolver or of the `automation.json` reader is missing or empty, the message names the file, its folder and a repair that also fits an installed plugin. Before, the resolver read a settings file through an empty helper as if it set nothing.
