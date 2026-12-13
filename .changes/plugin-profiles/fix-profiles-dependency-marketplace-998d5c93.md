---
bump: patch
---

### Fixed

- **A dependency declared as `{"name": ..., "marketplace": ...}` now resolves to that marketplace.** Profiles used to resolve it to the dependent plugin's own marketplace, so `playgrounds` asked for `playground@melodic-software`, which does not exist, instead of `playground@claude-plugins-official`. A bare-string dependency, or an object without a marketplace, still resolves to the dependent's marketplace.
