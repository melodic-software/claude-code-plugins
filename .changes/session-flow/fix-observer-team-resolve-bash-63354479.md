---
bump: patch
---

### Fixed

- On Windows, the session observer reads the repository's observer settings with Git Bash, found the same way the plugin's hooks find it, and no longer with the WSL relay in System32, which could leave the repository layer unloaded.
- When no bash is found, the session observer skips the repository layer and its `team_unread` usage row says so and how to fix it. When bash fails to start or times out, a `team_unread` row now names the error; before, none was written.
