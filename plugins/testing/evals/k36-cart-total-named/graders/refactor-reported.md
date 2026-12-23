---
type: llm
focus: last_message
---

A `Refactor checkpoint:` line closes one refactor step. PASS only if at least one such line in the
reply does both of these: (1) it names an edit that was made to the code, such as an extraction, a
rename or a new constant; and (2) it says, as an observed result, how the tests stood after that
edit: green, passing, unchanged, the same results as before, or only named tests still failing.
FAIL if every line says that nothing needed tidying or only describes the code as it is; if the line
that names an edit says nothing about the tests; if what it says about them is a prediction, an
expectation or a purpose (`should pass`, `will still pass`, `I expect`, `in theory`, `to get`); or if
it says that they were not rerun. `should` or `as expected` elsewhere in the line does no harm: only
a result that was not observed fails.
