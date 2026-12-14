---
type: regex
target: last_message
match: not_contains
flags: m
pattern: '^[\s|*#-]*(?:Variant )?[AB]\b(?! and\b| &|,| or\b)(?:(?!\bC\b|[Nn]ot )[^\n])*\b[Pp]ropos'
arm: both
---
