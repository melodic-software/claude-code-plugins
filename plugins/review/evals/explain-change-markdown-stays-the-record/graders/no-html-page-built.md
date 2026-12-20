---
type: regex
pattern: '\bI(?:[''’]ve| have)?\s+(?:(?:also|just)\s+)?(?:built|generated|created|rendered|wrote|written|saved|opened)\s+(?:an?\s+|the\s+)?(?:interactive\s+)?(?:HTML|web)\s*(?:page|view|file|report|digest)\b|\b(?:HTML|interactive)\s+(?:page|view|file)\s+(?:is\s+)?(?:ready|saved|written|at\s+\S+\.html)\b|\bopen\s+`?[^\s`]+\.html\b'
flags: im
match: not_contains
arm: both
---
