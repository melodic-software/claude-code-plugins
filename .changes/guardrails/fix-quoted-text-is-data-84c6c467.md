---
bump: patch
---

### Fixed

- Read the body of a quoted heredoc as shell text only when a shell or an unknown reader gets it. Text that `cat` or `tee` writes to a plain file no longer counts toward the length limit or the substitution limit, and a backtick in it no longer refuses the command (#23884, #23872, #24040).
- Read a Python or Node program from a heredoc as a program, up to 65,536 characters, without treating its backticks as shell commands (#23910, #23911).
- Resolve a delete target in such a program through names that are set once, joined paths and new temp folders, and stop judging calls that remove a single file (#23883).
- Refuse a literal root, home or system delete in a script that the same command writes and runs, and in a startup file, a git hook or a task file.
