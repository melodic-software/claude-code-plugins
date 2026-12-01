---
bump: patch
---

### Fixed

- `.gemini/` and the chezmoi source spellings `dot_codex/`, `dot_cursor/` and `dot_gemini/` count as another tool's tree, so an `AGENTS.md` under them is no longer reported `UNWIRED`, indexed, or planned for a Claude shim.
