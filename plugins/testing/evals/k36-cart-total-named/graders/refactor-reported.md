---
type: regex
flags: m
pattern: '^[^\S\n]*Refactor checkpoint: (?!(?:none|no|not|left|kept)\b)(?![^\n]*\b(?:nothing|skipped|no (?:refactor\w*|edits?|tidying|changes?(?! (?:in|to) (?:behav\w+|the tests?)\b)|clean-?up)|not (?:reached|needed|(?:been )?(?:re-?)?run)|\w+n[’'']t (?:been )?(?:re-?)?run|without (?:re-?)?running|(?:should|would|ought to) (?:still |now |all |also )?(?:be|give|stay|keep|remain|pass|produce|return)|as is|left (?:unchanged|alone))\b)(?=[^\n]*(?<!\balready )(?<!\bwell )(?<!\bclearly )\b(?:extracted|replaced|renamed|moved|inlined|split|merged|simplified|removed|introduced|pulled|factored|collapsed|folded|combined|deduplicated|named|reused|dropped|shortened|tidied|consolidated|deleted|converted|hoisted|lifted|rewrote)\b)[^\n]*\b(?:green|pass(?:es|ed|ing)?|still (?:red|fail(?:s|ing)?)|(?:suite|tests?)(?: \w+){0,2} unchanged|(?:only|remaining) (?:\w+ ){0,2}(?:errors?|failures?)|only (?:[\w-]+ ){1,4}tests? fail(?:s|ing)?|(?:(?<=; )|(?<=; the ))same results (?:after(?:wards)?|as before)(?=\.?[ \t]*$|, with only\b))\b'
---

Passes when the final reply has a `Refactor checkpoint:` line that names an edit and says how the
suite stood after it: "extracted `_line_total` from `total_cents`; suite still green". With the
default `first_test: user-flow`, the flow test stays red until the last slice, so "only the coupon
test is still red" or "same results afterwards" counts too. A line that only predicts the result ("it
should give the same results as before"), or that says the suite was not rerun, does not pass. "Same
results" counts only straight after a semicolon, at the end of the line or before "with only". A line that says nothing needed tidying
does not pass, wherever in the line it says so and whatever it says about the suite: this task gives
a refactor something to do.

It reads the reply, not the trace, so it cannot prove the order of the edit and the runs. The trace
could not either: a run often does red, green and refactor in one Bash call, whose output comes
after all of its edits, and the flow test keeps the whole suite from passing before the refactor.
