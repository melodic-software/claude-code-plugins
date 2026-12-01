---
bump: patch
---

### Changed

- `/fleet:reach`, its relay reference and the README no longer say every cross-platform agent turn prompts by design: such a turn may prompt, and the consumer's permission configuration and hooks decide. The skill tells agents to give a relay only `-p` and its prompt, with no permission, settings, MCP-config or extra-directory flag.
