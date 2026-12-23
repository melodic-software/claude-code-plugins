---
bump: patch
---

### Fixed

- `pull-request`: a quoted `enabled` value under another key no longer turns every `pre_ready` step back on, `fetch-annotations.sh` exits 2 when the check-runs response cannot be read, and the `corpus-trigger` warning prints only in a repository that has the lane planner.
- `commit`: `exec-bit-check.sh` reads a staged path with glob characters by its literal name.
- `babysit-prs`: a state or run-cache file that is not UTF-8 is handled like any other corrupt one, a corrupt lane record archive is reported as missing evidence, `--fix-commit` ignores surrounding whitespace, and a repository that declares a `userConfig`-only review key gets the documented note.

### Changed

- `babysit-prs`: the repository policy file is parsed once instead of twice, and a main-branch read that cannot change the queue-removal count is skipped.
