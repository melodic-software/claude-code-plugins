---
bump: patch
---

### Fixed

- `block-dangerous-git` refuses a guarded git command that `echo`, `printf`, zsh `print`, a `cat` of a heredoc, or a variable holding it prints into a shell. (#23874)
- `block-root-delete-target` refuses a root delete that zsh `print` or a variable prints into a shell. (#23874)
- Both guards judge every string literal of a Python, Node, Perl or Ruby program whose output goes into a shell. A program that hides the command on purpose is listed as not covered. (#23874)
