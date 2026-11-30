---
bump: patch
---

### Fixed

- The resume eval harness no longer writes plugin install records into the real plugin list. It moves the base snapshot's `enabledPlugins` map out of the snapshot's project settings and into each run's `--settings` file, so every run loads the same plugins and no session start records an install. A root built before this change is refused with a message to use a fresh `--root`.
