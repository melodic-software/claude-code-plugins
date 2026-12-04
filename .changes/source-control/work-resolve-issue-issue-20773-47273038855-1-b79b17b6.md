---
bump: none
---

Eval-only change to the `pull-request-reassess-*` cases. Their graders and samples cited `reassess.md` by line numbers that no longer pointed at the rules they named. They now cite `skills/pull-request/reference/reassess.md` by its section headings: "1. Read the limits" (a `refused` limit gives no verdict), "2. Read the evidence" (a failed evidence read or no stated goal gives no verdict), "3. Judge" (the verdicts and the JSON shape) and "5. Report". No shipped behavior changes.
