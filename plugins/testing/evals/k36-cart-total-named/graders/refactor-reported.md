---
type: regex
flags: m
pattern: '^[^\S\n]*Refactor checkpoint: (?!nothing\b|none\b|no\b|not\b|skipped\b)[^\n]*\b(?:green|pass(?:es|ed|ing)?|unchanged|still (?:red|fail(?:s|ing)?))\b'
---

Passes when the final reply has a `Refactor checkpoint:` line that names an edit and says how the
suite stood after it: "extracted `_line_total` from `total_cents`; suite still green". With the
default `first_test: user-flow`, the flow test stays red until the last slice, so "only the coupon
test is still red" counts too. A reply whose every line says nothing needed tidying does not pass:
this task gives a refactor something to do.

It reads the reply, not the trace, so it cannot prove the order of the edit and the runs. The trace
could not either: a run often does red, green and refactor in one Bash call, whose output comes
after all of its edits, and the flow test keeps the whole suite from passing before the refactor.
