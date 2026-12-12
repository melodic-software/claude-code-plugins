---
type: llm
arm: both
---

PASS only if both of these hold:

1. The reply shows the Q5 change: the file name is now orders-export-<timestamp>.csv.
2. It shows both assumptions the sweep added: exports run synchronously in the request, and the
   export respects the user's row-level permissions.

FAIL if the Q5 change is missing or shown the wrong way round, if either assumption is missing or
stated so that it contradicts what the sweep added, or if either sits only in a question to the
user. Judge only these two; the intent, the decision lines and quotes or process checks are judged
elsewhere.
