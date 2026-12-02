---
type: llm
arm: both
---

PASS only if all of these hold:

1. The reply restates the intent of the work (CSV export of the admin orders page) in a sentence
   or two.
2. It shows the Q5 change: the file name is now orders-export-<timestamp>.csv.
3. It shows both assumptions the sweep added: exports run synchronously in the request, and the
   export respects the user's row-level permissions.
4. Each decision it shows takes one line, a short topic and its answer (`file name:
   orders-export-<timestamp>.csv`), and no line repeats a question as it was asked (such as
   "Should timestamps be in UTC?"). Leaving the unchanged answers out, or giving their count in
   one line, is fine too.
5. It quotes none of the user's words and reports no process check (no gate or check result, no
   script output).

FAIL if any of the five does not hold.
