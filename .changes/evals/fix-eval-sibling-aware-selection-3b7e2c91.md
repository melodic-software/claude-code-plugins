---
bump: patch
---

### Fixed

- **`plugin-eval` `select`: a change to a plugin reaches the cases that load it as a sibling**: a case whose `plugins` entry loads a sibling plugin now resolves a bare skill or agent name against that sibling as well as its own plugin, and a `description` or `when_to_use` cut in the sibling runs the case when it is a triggering or no-fire case. An edit to `songwriting`'s `suno` skill now selects every case in another plugin that loads `songwriting` and names that skill, including by a bare tag.
- **`validate`: an absolute `plugins` entry inside the plugin fails**: it named the plugin only in the local checkout and passed, but cannot resolve in CI's copy of the plugin. It now fails like other entries that cannot load.
