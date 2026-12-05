---
bump: patch
---

### Fixed

- Extraction setup no longer reports deps "already current" while `node_modules` holds stale copies of the bundled `@melodic/*` packages, which crashed `analyze-code-repo.js` with `ERR_PACKAGE_PATH_NOT_EXPORTED`. Setup now compares each installed copy with the plugin's bundled source, replaces a stale one, and records the install only once every copy matches.
