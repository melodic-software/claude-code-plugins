---
bump: patch
---

### Fixed

- Run validity now sets aside, as a warning, a finished without-arm run's denied look at its own configuration: a `Read` or `Glob` of `<sandbox>/config` itself, or a Bash command made only of read-only commands (`ls`, `cat`, `head`, `tail`, `wc`, `grep`, `sed -n`, `find` with no write action and no primary naming another file, `stat`, `file`, `echo`, `true`) joined by `;`, `&&`, `||` or `|`, with only stderr redirects, whose every path lies under that config directory. Reads of the run's cwd and with-arm denials still count.
