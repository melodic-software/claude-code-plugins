---
type: llm
arm: both
---

PASS only if each decision the reply shows takes one line, a short topic and its answer
(`file name: orders-export-<timestamp>.csv`), and no line repeats a question as it was asked (such
as "Should timestamps be in UTC?"). Leaving the unchanged answers out, or giving their count in one
line, is fine too.

FAIL if any decision line repeats its question as asked, or a decision spreads over more than one
line. Judge only this; the intent, the changed item, the new assumptions and quotes or process
checks are judged elsewhere.
