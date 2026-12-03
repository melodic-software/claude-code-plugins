---
bump: patch
---

### Changed

- On Windows, `block-windows-drive-tmp` splits a command that names `/tmp` into segments in the same shell instead of a process substitution, so a Bash call that mentions a temp path starts one process fewer. Every verdict is unchanged; `hooks/bash-row-parity.test.sh` still matches its recorded 246 decisions ([#20556](https://github.com/melodic-software/claude-code-plugins/issues/20556)).
