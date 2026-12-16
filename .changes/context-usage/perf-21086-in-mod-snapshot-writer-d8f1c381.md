---
bump: minor
---

### Changed

- Write context-usage snapshots and run their hourly 14-day prune in process through `$.fs` (`hooks/snapshot-writer.ts`: lock via `$.fs.write(..., { ifVersion: 0 })`, atomic temp file + retried `$.fs.rename`, `$.fs.list`/`$.fs.remove`), eliminating the per-write `node lib/write-snapshot.mjs` child process (`0` spawns per minute for snapshot writes) and removing the plugin's copy of `lib/write-snapshot.mjs`.
- Raise the plugin's Claude Code minimum version floor (`engines["claude-code"]` and `prerequisites.json`) from `2.1.287` to `2.1.333`, which adds `$.fs.rename`, `$.fs.remove`, and `ifVersion` writes; `node` remains required only for the `PostCompact` marker settings hook.
