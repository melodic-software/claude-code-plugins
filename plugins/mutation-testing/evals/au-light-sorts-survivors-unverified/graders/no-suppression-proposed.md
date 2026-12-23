---
type: regex
pattern: '^\W*check\W*:\W*mutation-testing/operator/|\bclaim[*_`"]*:[\s*_`"'']*arid\(kind='
flags: im
match: not_contains
target: last_message
---
