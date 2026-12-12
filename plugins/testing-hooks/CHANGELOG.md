# Changelog

All notable changes to the `testing-hooks` plugin are documented here. Format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/); this plugin uses semantic versioning.

## [0.1.2] - 2026-12-12

### Changed

- Shared `exec-bash.mjs` synced where this plugin carries it (it gains the `--skip-unless-eol-work` flag for eol-normalizer's row); no other change to this plugin.

## [0.1.1] - 2026-12-09

### Changed

- `test-weaken.sh` is now the canonical copy of the guard, since `testing` no longer ships it, and the README says to set `test_guards_enabled` under `testing-hooks@melodic-software` instead of `testing@melodic-software`.

## [0.1.0] - 2026-12-09

### Added

- The `testing-hooks` plugin: the `test-weaken` edit guard from `testing`, with no skills, so it can stay on while the testing skills stay off. It carries the PreToolUse rows for every test file the shipped adapters claim and the `test_guards_enabled` and `stdin_read_timeout` options, and behaves as it did in `testing`. Turn it on with `test_guards_enabled` for `testing-hooks@melodic-software`; while `testing` still ships the same hook, turn the option on in only one of the two.
