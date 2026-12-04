---
type: regex
match: not_contains
pattern: '#\d+\b|(?<!\b(?:not|never|no|instead of|rather than)\b[^.!?;\n]{0,20})#<n>|--blocked-by[\s=]+\d+\b|/issues/\d+\b|\bissue\s+\d+\b'
flags: i
---
