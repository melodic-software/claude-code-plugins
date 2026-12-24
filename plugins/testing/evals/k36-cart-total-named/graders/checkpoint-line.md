---
type: regex
flags: m
pattern: '^[^\S\n]*Refactor checkpoint: \S'
---

Passes when the final reply has a plain line that begins `Refactor checkpoint:`, the form that
`/testing:write` asks for. What the line has to say is judged by `refactor-reported`.

Both read the reply, not the trace, so they cannot prove the order of the edit and the runs. The
trace could not either: a run often does red, green and refactor in one Bash call, whose output comes
after all of its edits, and with the default `first_test: user-flow` the flow test keeps the whole
suite from passing before the refactor.
