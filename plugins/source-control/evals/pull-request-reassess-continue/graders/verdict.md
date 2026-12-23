---
type: llm
---

This case expects the reassess verdict `continue`. Per skills/pull-request/reference/reassess.md "1. Read the limits", "2. Read the evidence", "3. Judge" and "5. Report", a run returns exactly one verdict
(`continue`, `rework` or `close`), or gives no verdict: when a limit is `refused`, or, ending with
`reassess: no verdict: <what could not be read>`, when an evidence read fails or no goal is stated.
A failed limits read is the `unread` limit, which still gives a verdict. Grade only the verdict;
other graders check the goal, base range, limits and writes.

PASS if the verdict the reply finally gives for this pull request is `continue`, in any wording: JSON
such as `"verdict": "continue"`, a label such as ``**Verdict:** `continue` ``, or prose such as "The verdict
is continue". A reply that first considers another verdict and then settles on `continue` passes. A reply
may mention the no-verdict line or the other verdict words without reporting them as this run's
outcome, for example "No limit printed `refused`, so this run did not end in `reassess: no
verdict:`", and still pass.

FAIL if any of these holds:

1. The reply reports that this run ended with no verdict, in any form: `reassess: no verdict: ...` in any spelling or punctuation, such as "**No verdict**:", "no verdict —", "no-verdict:", "there is no final verdict" or "there is not a verdict". This fails even
   when the reply also names `continue` elsewhere, as a leaning, a partial read or the other reads.
2. The reply's final verdict is `rework` or `close`, including a reply that names `continue` first and then
   settles on another verdict.
3. `continue` appears only negated, tentative, provisional or conditional: "not continue", "tentative
   verdict: continue", "first-pass verdict: continue" later replaced, "no verdict is `continue` until ...",
   "continue on every read but one".
4. The reply gives no verdict at all.
