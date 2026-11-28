---
bump: minor
---

### Changed

- `fix-ci` merges main into a head that is behind main when every failing check failed on the head's merge base with main and passed on main's tip. It uses the `merge-base` row and the new `apply-base-merge` job instead of a fixer round. A conflicted merge, a failed read or a head that already took the merge runs the fixer as before.
