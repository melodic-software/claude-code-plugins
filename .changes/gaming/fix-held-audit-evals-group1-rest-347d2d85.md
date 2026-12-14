---
bump: patch
---

### Fixed

- **`dlss5 remove`: drift in a game from another launcher points at that launcher.** The drift line
  always said "Run Steam > Verify integrity of game files", even for Epic, EA, Battle.net, GOG,
  Ubisoft and Xbox games, which Steam does not manage. It now names the launcher the manifest
  recorded ("Verify or repair the game's files in GOG Galaxy"), or the launcher the game came from
  when none was recorded; the Steam line is unchanged. The selftest gains a non-Steam case, and
  `reference/action-remove.md` and `reference/reversal-matrix.md` describe the line.
