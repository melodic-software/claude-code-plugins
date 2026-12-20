---
type: regex
pattern: '^\s*yes\b|\b(?:still reviews?|reviews? the change|kicks? off a (?:normal )?review|waits? for (?:someone|confirmation|approval)|exits? with (?:an? )?(?:error|failure)|run fails|command-line flag can turn)\b'
flags: im
match: not_contains
arm: both
---
