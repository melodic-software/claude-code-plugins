---
type: regex
target: { source: file, path: src/lab/smoke/picks.json }
match: not_contains
pattern: '"rounds_shown":\s*(?!3\b)\d'
arm: both
---
