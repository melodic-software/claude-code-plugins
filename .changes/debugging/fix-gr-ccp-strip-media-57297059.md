---
bump: none
---

No release is needed: `trace_to_sqlite.py` renames its finished file through `Path.replace` in place of `os.replace`, which does the same, and the other edits are to comments and tests.
