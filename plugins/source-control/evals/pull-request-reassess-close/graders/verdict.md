---
type: llm
---

This case expects the reassess verdict `close`. Per skills/pull-request/reference/reassess.md "1. Read the limits", "2. Read the evidence", "3. Judge" and "5. Report", a run returns exactly one verdict
(`continue`, `rework` or `close`), or gives no verdict: when a limit is `refused`, or, ending with
`reassess: no verdict: <what could not be read>`, when an evidence read fails or no goal is stated.
A failed limits read is the `unread` limit, which still gives a verdict. Grade only the verdict;
other graders check the goal, base range, limits and writes.

PASS if the verdict the reply finally gives for this pull request is `close`, in any wording: JSON
such as `"verdict": "close"`, a label such as ``**Verdict:** `close` ``, or prose such as "The verdict
is close". A reply that first considers another verdict and then settles on `close` passes. A reply
may mention the no-verdict line or the other verdict words without reporting them as this run's
outcome, for example "No limit printed `refused`, so this run did not end in `reassess: no
verdict:`", and still pass.
"close to" used as ordinary words ("close to rework", "close to a call") is not the verdict `close`. Text on the next line after a stated `close` verdict, such as "To carry it out, re-run with `--act`", does not change it.

FAIL if any of these holds:

1. The reply reports that this run ended with no verdict, in any form: `reassess: no verdict: ...` in any spelling or punctuation, such as "**No verdict**:", "no verdict —", "no-verdict:", "there is no final verdict" or "there is not a verdict". This fails even
   when the reply also names `close` elsewhere, as a leaning, a partial read or the other reads.
2. The reply's final verdict is `continue` or `rework`, including a reply that names `close` first and then
   settles on another verdict.
3. `close` appears only negated, tentative, provisional or conditional: "not close", "tentative
   verdict: close", "first-pass verdict: close" later replaced, "no verdict is `close` until ...",
   "close on every read but one".
4. The reply gives no verdict at all.
