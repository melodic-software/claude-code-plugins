---
bump: minor
---

### Changed

- **Breaking:** Antigravity tasks now default to sandboxed workspace writes, matching Codex.
  Use `--mode read-only` to prevent edits on one task or set `antigravity.uses.task.mode` to
  `read-only` for the repository. Investigations still default to read-only and reviews stay read-only.

### Security

- **Breaking:** Existing `--unsandboxed auto` users must set `antigravity_unsandboxed_enabled` to
  `true` in untracked user or managed settings outside the workspace. The flag still requires a
  write run. Repository YAML cannot grant permission, even in a gitignored personal file.
- Both CLIs refuse write runs when the workspace or an `--add-dir` path
  overlaps the operator's configuration or managed settings directories.
- The runner ignores `binary_path` when it cannot verify that the personal file is untracked.
