---
bump: patch
---

### Changed

- The destructive-guard launch monitor's Stop row runs in the background (`async: true`), so a turn end no longer waits for it. A silent guard failure it finds now reaches Claude on the next turn instead of showing to you at the turn end ([#20550](https://github.com/melodic-software/claude-code-plugins/issues/20550)).
