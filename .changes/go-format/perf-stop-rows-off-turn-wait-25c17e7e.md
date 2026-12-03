---
bump: patch
---

### Changed

- The end-of-turn Stop row runs in the background (`asyncRewake`), so a turn end no longer waits for it. With `go_format_end_of_turn` on, a file `goimports` cannot parse still exits 2 and wakes Claude with the parse error. A headless `claude -p` run ends before the background check reports; the git pre-commit entry still checks at commit ([#20550](https://github.com/melodic-software/claude-code-plugins/issues/20550)).
