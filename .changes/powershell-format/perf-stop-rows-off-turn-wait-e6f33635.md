---
bump: patch
---

### Changed

- The end-of-turn Stop row runs in the background (`asyncRewake`), so a turn end no longer waits for it. With `powershell_format_end_of_turn` on, a finding still exits 2 and wakes Claude with it. A headless `claude -p` run ends before the background check reports; CI linting is unchanged ([#20550](https://github.com/melodic-software/claude-code-plugins/issues/20550)).
