---
bump: minor
---

### Removed

- The pre-commit `lint` entry and its remote job `bash-format-remote-lint`: ShellCheck at commit took 5.3 to 6.4 s on Windows, over a git hook job's 3 s budget, so each repository's CI runs it instead. `git-hooks/lint.sh` stays for the end-of-turn row and manual runs, and `lint-full.sh` still runs in the pre-PR check and CI.

### Changed

- The remote `bash-format-remote-format` job is a top-level pre-commit job, no longer inside the `bash-format-remote` group. A `lefthook-local.yml` that skipped it inside the group must skip it at the top level, or the skip no longer applies.
- `entries.json` lists the removed `lint` entry under `retiredEntries` (no entry carries its check at commit), so `/bash-format:setup check` reports a copy installed before this release, and `apply install-git-hooks` removes its copy and marker, or replaces a still-wired copy with a stub that exits 0. A decline of the earlier `shell-check` entry now carries to `format` only.
