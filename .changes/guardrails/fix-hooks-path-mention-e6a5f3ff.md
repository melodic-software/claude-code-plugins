---
bump: patch
---

### Fixed

- `block-no-verify` no longer refuses a program because text near it names a git hooks path. It refuses program text only when that text holds a whole literal path into a git hooks folder and a call that writes, copies, moves or links to it. A path joined from pieces and a program that writes a git config file now pass. ([#23885](https://github.com/melodic-software/claude-code-plugins/issues/23885))
- `block-no-verify` judges the command that `xargs` or `find -exec` runs, so listing or reading a git hooks folder that way passes and writing into it stays refused, also when the list is piped into a child `sh -c`. When it cannot read the program, the list or an `xargs` option, it refuses the command.
- `block-no-verify` also refuses a PowerShell `Rename-Item`, `Expand-Archive` or `Invoke-WebRequest -OutFile` that writes into a git hooks folder, and `gawk` in-place edits in every spelling of the option.
