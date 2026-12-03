---
bump: patch
---

### Changed

- The pre-commit `lint` entry counts the files ShellCheck follows from a script's `source` lines
  and `# shellcheck source=` directives toward the 2,000-line limit, so a short script that
  sources a large library is linted with `--extended-analysis=false` at commit and with dataflow
  analysis in `lint-full`, and lanes are balanced by that count. A script sourcing a 2,867-line
  hook library no longer takes ShellCheck's dataflow pass over 4,900 lines at commit.
