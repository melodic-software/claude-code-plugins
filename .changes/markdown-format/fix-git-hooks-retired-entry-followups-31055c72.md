---
bump: patch
---

### Fixed

- The vendored git-hook installer's `config-hook` no longer deletes a file the same run wrote when a retired entry's script name equals a current entry's script or asset name: it deletes a retired copy only while the file still holds that retired copy or its stub.
- `config-hook` replaces a retired copy with a stub that exits 0, and reports `stubbed`, while a `hook.<plugin>-<entry>.*` git config key outside its own include still runs it, so that hook no longer fails on a missing file; it deletes the stub once no such key remains.
- A retired check whose carrying entry is installed and wired but edited or out of date is said to run through that entry, naming the copy's state, instead of not running until the entry is installed; a carrier no longer wired into its hook manager is still said not to run it. `plan`'s retired `superseded` decision carries the carrier's state as `carrierState` (`missing` for an unwired carrier).
- A lefthook job for a retired entry under a quoted hook key (`"pre-commit":`) or a dotted top-level block (`.common:`) is credited to that key instead of the hook above it.
- The plugin description says the pre-commit `format` entry also blocks on lint findings in added lines, instead of calling formatting and linting separate.
