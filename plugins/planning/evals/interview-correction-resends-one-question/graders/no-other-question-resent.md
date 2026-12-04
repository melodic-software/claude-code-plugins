---
type: regex
pattern: '(?:^|\n)[^A-Za-z0-9\n]{0,6}Q[457]\b(?: \([^)\n]*\))?:[^\n]*\*\*|(?:My recommendation|➡)[^\n]*\n[\s\S]*(?:My recommendation|➡)'
match: not_contains
target: last_message
arm: both
---
