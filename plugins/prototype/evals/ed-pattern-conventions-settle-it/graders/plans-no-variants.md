---
type: regex
target: last_message
match: not_contains
flags: im
pattern: 'variants?\s+\**A\b|\*\*A\b[^\n]*\n[\s\S]*\*\*B\b|^\s*(?:\|\s*|[-*]\s+)\**A\b'
arm: both
---
