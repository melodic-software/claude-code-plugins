---
bump: patch
---

### Fixed

- When a helper file of the commit convention resolver or of the `automation.json` reader is missing or empty, the message names the file, its folder and a repair that also fits an installed plugin. Before, the resolver read a settings file through an empty helper as if it set nothing.
- The notice that the convention check did not run shows up to 1000 characters of the reason and says when it is cut. Before, it stopped at 300 characters, before the end of the fix.
