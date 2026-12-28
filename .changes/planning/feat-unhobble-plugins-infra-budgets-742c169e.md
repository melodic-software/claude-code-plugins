---
bump: patch
---

### Changed

- Add a zero-fork bash pre-filter in `hooks/hooks.json` before `own-folder-gate.mjs` (it forwards any call naming `planning`, `.claude/plugins` or a path through a `plugins/` folder), switch `plan-reviewer` and `upload-reader` to `model: inherit`, and raise `upload-reader` `maxTurns` from `6` to `12`. The interview's shared lane passes `model: opus` to `upload-reader` when the session runs on a weaker model, so untrusted uploads are still read at `opus` or stronger.
