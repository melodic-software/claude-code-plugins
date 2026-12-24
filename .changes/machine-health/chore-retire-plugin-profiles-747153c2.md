---
bump: minor
---

### Removed

- **Breaking:** the monthly run wrapper no longer takes `-PluginProfile`, because the `plugin-profiles`
  plugin is retired. A scheduled task that passes it fails to start once the wrapper is refreshed. Run
  `/machine-health:setup schedule` to refresh the wrapper and replace the task.
  `/machine-health:setup` reports such a task instead of offering to refresh the wrapper alone.
