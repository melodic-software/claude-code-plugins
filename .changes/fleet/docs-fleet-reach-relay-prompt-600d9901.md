---
bump: patch
---

### Changed

- `/fleet:reach` no longer says every cross-platform agent turn prompts by design. It names the one shape a consumer's hook may pass without a prompt, an R1 relay to this machine's own `claude.exe` with only `-p` and a prompt starting `SendMessage to`, and says every other flag, prompt or route still prompts.
