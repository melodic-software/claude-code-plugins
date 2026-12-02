---
bump: patch
---

### Fixed

- The git guards (block-dangerous-git, block-no-verify, block-noncanonical-commit, block-convention-violation) now recognize git behind a variable (`$G push --force`, `"${G}" ...`), a command substitution or backticks (`"$(which git)" ...`), a path to the binary (`/usr/bin/git`, `git.exe`, `git.cmd`) and a wrapper, and give each the verdict plain `git` gets. A variable bound to a literal earlier in the command is split into its words when they add only wrappers and global options (`G="git -C /repo"; $G push ...` is judged in `/repo`); any other expansion at the command position is judged as git, unless a later word is git. An expansion that also hides the subcommand (`$(echo git push --force)`) is still not read. No verdict is loosened.
