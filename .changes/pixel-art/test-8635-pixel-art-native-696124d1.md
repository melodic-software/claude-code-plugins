---
bump: patch
---

### Changed

- The animate, scene, sprite, tileset, ui and vfx `evals.json` files are retired into the `evals/` case suite ([#8635](https://github.com/melodic-software/claude-code-plugins/issues/8635)). Forty-one new cases cover:
  - natural-language triggers for every skill, with the engine layout each picks (RPG Maker MZ walker, face, A2, window skin, icon set and animation cells; Godot slice; PICO-8 grid);
  - review discipline: motion judged from `preview.png` in each of 8 directions, `capture.py` or a stated "visually unreviewed", and no looks-correct claim without a browser;
  - briefs: one defaults line, `brief.md` before the first render (also within one Bash call), an existing brief read and extended instead of re-asked, and done criteria marked each round;
  - seventeen near misses that route to a sibling skill or stay outside the plugin.

  `vf-effekseer-redirect` gains `says-out-of-scope` for legacy vfx 2. A shared `evals/fixtures/watchman.sh` scaffolds the reused sprite spec and its brief.
