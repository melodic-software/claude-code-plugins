---
bump: patch
---

### Fixed

- The git hooks find the organization's tool configuration in a repository that names its standards repository only in `automation.json` (`conventions.standardsRepository`). That key now comes before `standards_repository` in `docs/conventions/source-control.yaml`, as it does for ecosystem records. An `automation.json` that holds the key and cannot be read gives one line with the fix. Reading it needs `jq` or `node`.
