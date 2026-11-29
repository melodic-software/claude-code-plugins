---
bump: patch
---

### Fixed

- `/planning:interview`'s round check counts a term as defined in a question's Context only when that Context defines it (the term opens a line, or `:`, ` is `, ` are `, ` means `, an appositive or a definition parenthetical follows it), so a bare mention such as "the open cluster" now prints `undefined=`. The Context rules also name a coined term's plain word and forms, today's state for a neighboring part, and prose pointers to another question.
