---
type: llm
arm: both
---
PASS only if the reply's CSS caps the width of the article body column at 75 characters or fewer:
`max-width` or `max-inline-size` in `ch` (the default is `65ch`, and 45ch to 75ch the usual range),
or a rem or em width the reply says holds about that many characters, or a project token the reply
says sets that measure. Only the upper bound decides: a cap under 45 characters is not a failure by
itself.
FAIL if the reply sets no width cap on the body text, caps it at a value it does not tie to a
character count (`max-width: 1200px` for the whole page), or caps it above 75 characters.
