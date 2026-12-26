---
bump: patch
---

### Fixed

- Block additional git hook bypass forms (`rm`/`rmdir`/`unlink`/`mv` of active hooks, carried `export LEFTHOOK=0`/`SKIP=...` on commit/push, and unambiguous `--no-verify` abbreviations) while keeping `.sample` hook cleanup allowed.
- Unwrap launchers and child shells in `merge-guard.sh` so lifting hold labels behind `timeout`, `env`, `sudo`, or `bash -c` is refused.
- Consolidate guardrails tool-and-form telemetry emission through `guard::emit_form_tel`.
- Remove dead ShellCheck suppressions in `block-root-delete-target-temp.test.sh`.

### Changed

- Allow both remote branch deletion spellings (`git push origin :branch` and `git push --delete`/`-d`) while continuing to refuse force pushes and `--prune`.
