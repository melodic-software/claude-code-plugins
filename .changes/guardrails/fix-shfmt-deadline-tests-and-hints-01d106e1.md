---
bump: patch
---

### Fixed

- A shfmt refusal says to escape `find`'s grouping parentheses only when the `(` shfmt stops at belongs to a `find` command. A `(` in another command on the same line, as in `find . -name x; ls -d (a|b)*`, gets the zsh check again.
