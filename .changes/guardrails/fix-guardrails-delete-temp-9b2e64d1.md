---
bump: patch
---

### Fixed

- `block-root-delete-target` allows the delete of a `mktemp -d` folder when the same command also holds a quoted heredoc for a program that is not a shell, or changes folder with `cd` and gives `mktemp` no template. When a failed `cd` can skip the `mktemp`, the delete must be in the same `&&` chain.
- `block-root-delete-target` allows a wildcard with a fixed start directly under a temp root, such as `/tmp/probe-*`, and judges each entry it matches. A refusal of a wildcard names the wildcard, not its folder.
- A refusal that hands the command to the owner now says that a fix it names is allowed.
