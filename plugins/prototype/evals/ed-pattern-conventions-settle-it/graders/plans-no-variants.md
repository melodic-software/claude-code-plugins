---
type: regex
target: last_message
match: not_contains
flags: m
pattern: '\b[Vv]ariants?\s+\**A\b(?!\s+(?:is|was)\b)|^\s*(?:\|\s*|[-*]\s+)?\**A\**\s*[·:|.)–—][\s\S]*^\s*(?:\|\s*|[-*]\s+)?\**B\**\s*[·:|.)–—]|^\s*[-*]\s+\**A\b[^\n]*\n\s*[-*]\s+\**B\b'
arm: both
---
