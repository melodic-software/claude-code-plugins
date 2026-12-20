---
bump: minor
---

### Added

- Support repeatable `--target <repo>` and `--target corpus-only` in `video-digest` (`run-watch.js`, `watch-state.js`, `run-resume.js`, and `context/watch-pipeline.md`), keeping single `--target <repo>` backward-compatible.
- Support explicit `single-visual-session` gap rows in `key-frames/visual-gaps.md` and `check-watch-outcomes.js` so chapters with one unique visual pass `session-synthesis-depth` once that frame is promoted, without loosening talking-head or zero-frame rejection.
- Probe local `yt-dlp-ejs` readiness in `video-digest` `preflight.mjs` and classify YouTube `n challenge solving failed` errors distinctly from datacenter HTTP 403 refusals with local `yt-dlp[default]` / `yt-dlp-ejs` remediation.

### Changed

- Consolidate the `distill` phase checklist into the book and web-corpus progress-file templates in `skills/distill/context/templates.md`, remove `skills/distill/templates/checklist.md`, and name the progress file as the sole cross-session resume artifact.

### Fixed

- Escape pipe characters and collapse newlines across `render-triage-log.js`, `render-quality-audit.js`, and `render-key-frames-manifest.js` via a shared GFM table-cell sanitizer, and add `## Prioritized items` to `templates/recommendations/menu.md` (`MD001`, `MD056`).
- Skip wildcard and placeholder patterns (`/[<>{}*$]/`) in `relayout-references.js` `lookUp` before flagging backticked paths as missing.
