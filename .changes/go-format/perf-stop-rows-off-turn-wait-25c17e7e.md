---
bump: patch
---

### Changed

- The end-of-turn Stop row runs in the background (`asyncRewake`), so a turn end no longer waits for it. With `go_format_end_of_turn` on, a file `goimports` cannot parse still exits 2 and wakes Claude with the parse error, once per distinct set of findings in a session: a repeat of the findings it last reported exits 0, so an error Claude cannot fix does not wake it at every turn end. A clean check clears the record, so a finding that comes back wakes Claude again, and a run that skipped a missing tool leaves it. Runs are not serialized, so a late, older clean run can clear a newer record; that costs at most one repeat wake for the same findings. Likewise, a slow older run can wake Claude once about findings a newer run already saw fixed. The record is a hash per session under the plugin data directory, or the repository's git directory when that is unset; a wake lost at a `-p` teardown or session exit still counts as reported, so resuming that session does not repeat it until the findings change. A headless `claude -p` run ends before the background check reports; the git pre-commit entry still checks at commit ([#20550](https://github.com/melodic-software/claude-code-plugins/issues/20550)).
