---
bump: patch
---

### Fixed

- `audit-performance` identifies processes by their executable on Linux, not by their comm name. Node 24 names its processes `MainThread`, Node 26 `node-MainThread`, and `npm exec` rewrites its title, so `processes.node_or_bun` read 0 while dozens of Node MCP and language servers ran, and the orphan verdict could not see a Node orphan. The engine now reads the `/proc/<pid>/exe` link target (a kernel-recorded path, never `cmdline`) and matches its file name.
- `fan_out.config_liveness` and `processes.claude_processes` count only Claude Code processes: a `claude` or `claude.exe` image, or a binary in a `claude/versions/` directory. Before, every `node` and `bun` process counted as a session, so a Windows run reported 25 of 45 "sessions" predating a settings write when most were MCP servers, and any tool with `claude` in its name counted too.
