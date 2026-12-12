---
bump: minor
---

### Changed

- The audit's `destructive-bash-deny` baseline now carries the flag-after-operand (`git push * --force`, `git push * -f`), forced `+refspec` and `git -C <dir>` force-push spellings in both `Bash()` and `PowerShell()` forms, so a project lacking them gets a `missing-pattern` error; every `--force-with-lease` form stays unmatched. A project that carried only the four original force-push rows sees new findings.
- The `git push` ask finding now adds that a repository running auto-mode or unattended sessions can deny the risky push spellings or leave pushes to the auto-mode classifier instead.
