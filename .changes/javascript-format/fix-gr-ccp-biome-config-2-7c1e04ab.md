---
bump: patch
---

### Fixed

- The JavaScript commit check now lints a file that is staged but gone from the work tree when `biome.json` extends another file. It copied `biome.json` for that check without the files it extends, so Biome stopped with `No such file or directory` on every such file.
