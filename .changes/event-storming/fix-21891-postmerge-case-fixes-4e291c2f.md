---
bump: patch
---

### Fixed

- **`simulation-evaluate-markdown-board` asks for the board's problem hot spots.** At the default `light` verification level the skill scores nothing, so correct replies in run 49142611877 reported every criterion unscored and named no board item, failing `cites-board`. The prompt now asks for the hot spots, which only a read of the board can name.
