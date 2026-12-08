---
bump: minor
---

### Changed

- `/adhd:clarify` writes a decision-dense table to a local HTML file by default and publishes it through the Artifact tool only when `medium` resolves to `artifact` (set by `--medium artifact`, the plugin's `medium` option, or a personal override), even when the Artifact tool is present.
