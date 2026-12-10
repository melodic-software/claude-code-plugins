---
bump: patch
---

### Fixed

- `nested-agents-check.sh` (audit check N1) no longer reports an `AGENTS.md` in a chezmoi source tree of a tool directory, such as `dot_gemini`, `dot_claude`, `dot_codex`, `dot_cursor`, or an attribute-prefixed form like `private_dot_claude`, as a nested project `AGENTS.md`. Chezmoi renders those files into the home directory, outside the repository. The `.gemini` tree is now skipped alongside `.claude`, `.codex` and `.cursor`.
