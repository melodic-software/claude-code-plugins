# Fixture page for https://git-scm.com/docs/git-fsmonitor--daemon

- The Git docs name the built-in fsmonitor daemon, `core.fsmonitor=true` (Windows and macOS; Linux since 2.55.0; network-mounted repositories refused unless `fsmonitor.allowRemote=true`)
- Judgment: enable fsmonitor in each worktree
