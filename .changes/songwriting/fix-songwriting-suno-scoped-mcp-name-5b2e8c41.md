---
bump: patch
---

### Fixed

- `suno` and `setup` name the `suno` plugin's server as `plugin:suno:suno`, the name Claude Code's `/mcp` menu lists, in their sign-in lines. A signed-out line names the server whose tool failed, so a Suno server the user added under another name keeps that name; text for other tools keeps pointing at Suno's setup page.
