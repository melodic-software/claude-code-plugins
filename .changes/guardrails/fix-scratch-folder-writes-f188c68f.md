---
bump: patch
---

### Fixed

- `block-no-verify` no longer refuses an archive or a copy into a scratch folder that a variable names. It follows the variable through loops, functions, `cd` and `mktemp`, and judges every path it can hold.
- `block-no-verify` now refuses a write into the git directory through a variable, such as `d=.git/hooks; cp x $d/pre-commit`.
- `block-no-verify` treats `$$`, `$PPID` and `$RANDOM` in a folder name as unknown, and refuses the write when an existing folder or link that the name could match leads into a git directory.
- `block-no-verify` judges every spelling of the extract folder: `tar -C.git`, `tar --dir .git`, `tar xfC a.tar .git`, `bsdtar --cd .git` and `unzip -d.git`, and `rsync --backup-dir DIR` with a space.
- `block-no-verify` reads a leading `~` before a variable as the home folder, and sees a link to `.git` that the command makes outside a `bash -c` script.
- Its refusal no longer calls a folder a git hooks directory when it only cannot tell.
- `block-root-delete-target` reads `$UID` as the real user number, a `HOME` that the command sets, and `$$` inside a path.
