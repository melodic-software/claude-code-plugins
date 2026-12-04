---
bump: patch
---

### Changed

- On Windows, `block-windows-drive-tmp` learns whether POSIX `/tmp` is the user temp directory from the `/tmp` line of `/proc/mounts` (its `usertemp` option, or a source equal to `%TEMP%`) instead of running `cygpath` twice and `mount`, so a Bash call that names a temp path no longer forks them. When `/proc/mounts` is unreadable or has no `/tmp` line, the guard runs the old probes. A host where `mount` and `/proc/mounts` disagree about `/tmp` now follows `/proc/mounts` ([#20556](https://github.com/melodic-software/claude-code-plugins/issues/20556)).

### Fixed

- On Windows, `block-windows-drive-tmp` now blocks a copy, move or creation into a drive-root temp path in three forms it let through: a trailing redirect or a `find -exec ... \;` terminator taken as the destination (`cp ./a /c/tmp/x 2>&1`, `cp a C:/tmp/x >/dev/null`, `find . -exec cp {} /c/tmp/ \;`), a write on one line of a multi-line command (`cp ./a /c/tmp/x` then `echo done`), and a write inside a subshell, an unquoted `$(...)` or backticks (`(mkdir -p /c/tmp/x)`, `echo $(touch C:/tmp/y)`). The new checks skip heredoc bodies and `#` comments, which are checked as before.
