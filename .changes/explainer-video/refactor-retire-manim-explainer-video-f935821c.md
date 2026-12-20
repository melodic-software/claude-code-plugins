---
bump: major
---

### Removed

- **Breaking:** retire the ManimCE renderer (`manim[typst]==0.21.0`, `scripts/render.py`, `scripts/narration.py`, `scripts/fixtures/defects.py`, `skills/produce/examples/pythagoras.*`, and the `explainer-manim` encode profile) and drop its 38 transitive dependencies and C/Cairo/Pango source-build exceptions.

### Changed

- Standardize `/explainer-video:produce` on the Playwright HTML/SVG + `ffmpeg` 4K stills renderer (`scripts/stills.py`) for both topic and `storyboard.json` inputs, installing `playwright` and `greenlet` from hash-checked wheels only on Python 3.12 or later.
