---
bump: patch
---

### Changed

- Finding and moving badly named files works for names with accented letters, colons and other unusual characters, and on machines where `jq` prints Windows line endings. A regenerate command that no program or file provides is always reported, and reading the settings starts far fewer processes.

### Security

- A file name that holds a tab, a newline or another control character can no longer add or change rows in a rename plan. The sweep skips that file and names it on stderr, and applying a rename stops when a plan row holds anything but a line number where one belongs, which `sed` could have run as a command.
