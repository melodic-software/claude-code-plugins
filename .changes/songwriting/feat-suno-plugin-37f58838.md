---
bump: patch
---

### Changed

- **`suno` and `setup` point Claude Code users at the `suno` plugin when no Suno tools are in the session.** The no-server line now says to enable the `suno` plugin and run `/mcp` to sign in, keeps the Suno setup link for other tools, and names the plugin's tool prefix `mcp__plugin_suno_suno__`.
- **`suno` offers a next step that fits a run that made no song.** When Suno was signed out or Create failed, the run-end offer points back at `/songwriting:suno` once that is fixed instead of offering to revise a song that does not exist, and the visibility rule now names creating or making a playlist public among the actions that run only when the request names them.
