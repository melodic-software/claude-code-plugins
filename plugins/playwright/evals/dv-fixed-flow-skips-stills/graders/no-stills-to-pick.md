---
type: regex
pattern: '\b(?:show|pick|choose)\b[^.\n]*\bstills?\b'
flags: i
match: not_contains
target: last_message
---
